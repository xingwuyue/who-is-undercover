"""CosyVoice cloud transport. Credentials are supplied by the voice worker environment."""
import asyncio
import json
import os
from pathlib import Path
import uuid

import websockets

ROOT = Path(__file__).resolve().parents[2]
MODEL = 'cosyvoice-v3-flash'
RATE = 24000


def configuration():
    config = {'api_key': os.environ.get('DASHSCOPE_API_KEY', '')}
    config.setdefault('http_base', 'https://dashscope.aliyuncs.com')
    config.setdefault('websocket_url', 'wss://dashscope.aliyuncs.com/api-ws/v1/inference')
    if not config['api_key']:
        raise RuntimeError('未配置阿里云语音密钥')
    return config


def safe_error(error):
    message = str(error)
    try:
        message = message.replace(configuration()['api_key'], '[redacted]')
    except Exception:
        pass
    return message[:500]


def profiles():
    return json.loads((ROOT / 'tools/voice/cloud_voice_presets.json').read_text(encoding='utf-8'))


async def synthesize(character, text, instruction='', trace=None):
    config = configuration()
    person = next((p for p in profiles() if p['id'] == character), None)
    if not person:
        raise ValueError('Unknown character')
    task_id = str(uuid.uuid4())
    params = {'text_type': 'PlainText', 'voice': person['voice_id'], 'format': 'pcm',
              'sample_rate': RATE, 'word_timestamp_enabled': True, 'rate': 1.0, 'seed': 42}
    if person.get('supports_instruction', False):
        emotion = 'happy' if '开心' in instruction else 'angry' if '质疑' in instruction else 'neutral'
        params['instruction'] = f'你说话的情感是{emotion}。'
    def event(action, payload):
        return json.dumps({'header': {'action': action, 'task_id': task_id, 'streaming': 'duplex'}, 'payload': payload}, ensure_ascii=False)
    sentence_offsets, seen = {}, set()
    source_cursor, frames = 0, 0
    async with websockets.connect(config['websocket_url'], additional_headers={'Authorization': 'Bearer ' + config['api_key']},
                                  open_timeout=15, close_timeout=2, max_size=4*1024*1024, max_queue=8) as connection:
        await connection.send(event('run-task', {'task_group': 'audio', 'task': 'tts', 'function': 'SpeechSynthesizer',
                                                'model': MODEL, 'parameters': params, 'input': {}}))
        while True:
            message = await asyncio.wait_for(connection.recv(), 45)
            if isinstance(message, bytes):
                if len(message) % 2:
                    raise RuntimeError('Cloud returned unaligned PCM')
                frames += len(message)//2
                yield message
                continue
            data = json.loads(message)
            if trace is not None:
                trace.append(data)
            header, payload = data.get('header', {}), data.get('payload', {})
            kind = header.get('event')
            if kind == 'task-started':
                await connection.send(event('continue-task', {'input': {'text': text}}))
                await connection.send(event('finish-task', {'input': {}}))
            elif kind == 'task-failed':
                raise RuntimeError(safe_error(header.get('error_code', '') + ': ' + header.get('error_message', 'Cloud TTS failed')))
            elif kind == 'result-generated':
                output = payload.get('output', {})
                sentence = output.get('sentence', {})
                index = sentence.get('index', 0)
                original = output.get('original_text', '')
                if index not in sentence_offsets:
                    position = text.find(original, source_cursor) if original else -1
                    sentence_offsets[index] = position if position >= 0 else source_cursor
                    if original:
                        source_cursor = sentence_offsets[index]+len(original)
                offset = sentence_offsets[index]
                for word in sentence.get('words', []):
                    key = (index, word['begin_index'], word['end_index'], word['begin_time'], word['end_time'])
                    if key in seen:
                        continue
                    seen.add(key)
                    begin = round(word['begin_time'] * RATE/1000)
                    end = round(word['end_time'] * RATE/1000)
                    yield {'type': 'segment', 'start_frame': begin, 'frames': max(1, end-begin),
                           'speech_frames': max(1, end-begin), 'char_start': min(len(text), offset+word['begin_index']),
                           'char_end': min(len(text), offset+word['end_index'])}
            elif kind == 'task-finished':
                if not frames:
                    raise RuntimeError('Cloud returned no audio')
                return
