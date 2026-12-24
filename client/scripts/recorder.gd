extends Node
## Real-time game viewport and Master bus capture. FFmpeg runs off the game thread.

signal status_changed(message: String, can_open_folder: bool)

const FPS := 30
var frame_size := Vector2i(1920, 1080)
const TAIL_SECONDS := 3.0

var output_directory := OS.get_system_dir(OS.SYSTEM_DIR_MOVIES).path_join("谁是卧底录像")
var last_video := ""
var _base_path := ""
var _capture: AudioEffectCapture
var _audio_file: FileAccess
var _mix_rate: int
var _window: Window
var _previous_scale_mode: Window.ContentScaleMode
var _started_at := 0
var _end_at := 0
var _next_frame := 0
var _audio_error := ""
var _audio_gap := false
var _thread: Thread
var _mutex := Mutex.new()
var _wake := Semaphore.new()
var _pending_frame: Image
var _pending_index := 0
var _finish_at_frame := 0

func _ready() -> void:
	set_process(false)

func is_busy() -> bool:
	return _thread != null

func is_recording() -> bool:
	return _capture != null

func start() -> bool:
	if is_busy():
		return false
	var ffmpeg := _find_ffmpeg()
	if ffmpeg.is_empty() or DisplayServer.get_name() == "headless":
		status_changed.emit("无法录制 · 需要图形窗口和 FFmpeg", false)
		return false
	if not output_directory.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output_directory) != OK:
		status_changed.emit("无法创建录像文件夹", false)
		return false
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	_base_path = output_directory.path_join("谁是卧底_%s_%s" % [stamp, Crypto.new().generate_random_bytes(4).hex_encode()])
	_audio_file = FileAccess.open(_base_path + ".pcm", FileAccess.WRITE)
	if _audio_file == null:
		status_changed.emit("无法写入录像文件夹", true)
		return false
	var silence := PackedByteArray()
	silence.resize(8)
	# Keep an audio stream even if every game sound is disabled.
	if not _audio_file.store_buffer(silence):
		_audio_file.close()
		_audio_file = null
		DirAccess.remove_absolute(_base_path + ".pcm")
		status_changed.emit("无法写入录像文件夹", true)
		return false
	_mix_rate = roundi(AudioServer.get_mix_rate())
	_next_frame = 0
	_finish_at_frame = 0
	_pending_frame = null
	_started_at = 0
	_end_at = 0
	_audio_error = ""
	_audio_gap = false
	last_video = ""
	_wake = Semaphore.new()
	_thread = Thread.new()
	if _thread.start(_encode.bind(ffmpeg, _base_path, _mix_rate)) != OK:
		_thread = null
		_audio_file.close()
		_audio_file = null
		DirAccess.remove_absolute(_base_path + ".pcm")
		status_changed.emit("无法启动录像编码", true)
		return false
	_window = get_window()
	_previous_scale_mode = _window.content_scale_mode
	_window.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 2.0
	AudioServer.add_bus_effect(0, _capture)
	RenderingServer.frame_post_draw.connect(_capture_frame)
	set_process(true)
	status_changed.emit("● 录制中", false)
	return true

func finish_after_result(seconds: float) -> void:
	if _capture:
		_end_at = Time.get_ticks_usec() + roundi(maxf(TAIL_SECONDS, seconds) * 1000000.0)

func finish() -> void:
	if _capture == null:
		return
	var frame_count := _next_frame
	if _started_at != 0:
		frame_count = maxi(frame_count, ceili((Time.get_ticks_usec() - _started_at) * FPS / 1000000.0))
	_release_capture()
	_mutex.lock()
	_finish_at_frame = maxi(frame_count, 1)
	_mutex.unlock()
	_wake.post()
	status_changed.emit("正在保存录像…", false)

func open_folder() -> void:
	if DirAccess.dir_exists_absolute(output_directory):
		OS.shell_open(output_directory)

func _process(_delta: float) -> void:
	if _capture:
		_drain_audio()
		if _end_at > 0 and Time.get_ticks_usec() >= _end_at:
			finish()
	if _thread != null and not _thread.is_alive():
		_release_capture()
		var result: Dictionary = _thread.wait_to_finish()
		_thread = null
		set_process(false)
		if result.has("error") or not _audio_error.is_empty():
			var details := _audio_error if not _audio_error.is_empty() else String(result.error)
			if not FileAccess.file_exists(_base_path + ".video.mp4"):
				DirAccess.remove_absolute(_base_path + ".pcm")
			push_warning("录像导出：%s" % details)
			status_changed.emit("录像未完整保存 · 点击查看文件夹", true)
			return
		last_video = String(result.path)
		status_changed.emit("录像已保存（音频有掉帧）" if _audio_gap else "录像已保存", true)

func _capture_frame() -> void:
	var now := Time.get_ticks_usec()
	var index := floori((now - _started_at) * FPS / 1000000.0) if _started_at > 0 else 0
	if index < _next_frame:
		return
	var frame := _window.get_texture().get_image()
	if frame == null or frame.is_empty():
		return
	if _started_at == 0:
		_started_at = now
	_next_frame = index + 1
	_mutex.lock()
	var needs_wake := _pending_frame == null
	_pending_frame = frame
	_pending_index = index
	_mutex.unlock()
	if needs_wake:
		_wake.post()

func _drain_audio() -> void:
	var count := _capture.get_frames_available()
	if count == 0:
		return
	if _capture.get_discarded_frames() > 0:
		_audio_gap = true
	if not _audio_file.store_buffer(_capture.get_buffer(count).to_byte_array()):
		_audio_error = "音频文件写入失败"
		finish.call_deferred()

func _release_capture() -> void:
	if _capture == null:
		return
	RenderingServer.frame_post_draw.disconnect(_capture_frame)
	_drain_audio()
	for index in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, index) == _capture:
			AudioServer.remove_bus_effect(0, index)
			break
	_capture = null
	_audio_file.close()
	_audio_file = null
	_window.content_scale_mode = _previous_scale_mode

func _exit_tree() -> void:
	if _thread != null:
		finish()
		_thread.wait_to_finish()

func _encode(ffmpeg: String, base: String, mix_rate: int) -> Dictionary:
	var video := base + ".video.mp4"
	var pcm := base + ".pcm"
	var temporary := base + ".export.mp4"
	var output := base + ".mp4"
	var encoder := OS.execute_with_pipe(ffmpeg, PackedStringArray([
		"-hide_banner", "-loglevel", "error", "-nostdin", "-n",
		"-f", "image2pipe", "-c:v", "mjpeg", "-framerate", str(FPS), "-i", "pipe:0",
		"-an", "-c:v", "libx264", "-preset", "veryfast", "-crf", "17",
		"-threads", "4", "-pix_fmt", "yuv420p", video
	]))
	if encoder.is_empty():
		return {"error": "FFmpeg 启动失败"}
	var pipe: FileAccess = encoder.stdio
	var previous := PackedByteArray()
	var written := 0
	var ok := true
	while ok:
		_wake.wait()
		_mutex.lock()
		var frame := _pending_frame
		var target := _pending_index
		var finish_at := _finish_at_frame
		_pending_frame = null
		_mutex.unlock()
		if frame != null:
			var jpeg := _encode_frame(frame)
			if jpeg.is_empty():
				ok = false
				break
			ok = _write_frames(pipe, jpeg if previous.is_empty() else previous, target - written)
			ok = ok and pipe.store_buffer(jpeg)
			previous = jpeg
			written = target + 1
		if finish_at > 0:
			ok = ok and not previous.is_empty() and _write_frames(pipe, previous, finish_at - written)
			break
	pipe.close()
	var pid: int = encoder.pid
	var deadline := Time.get_ticks_msec() + 15000
	while OS.is_process_running(pid) and Time.get_ticks_msec() < deadline:
		OS.delay_msec(20)
	if OS.is_process_running(pid):
		OS.kill(pid)
		return {"error": "FFmpeg 编码未能结束"}
	if not ok or OS.get_process_exit_code(pid) != 0:
		return {"error": "FFmpeg 画面编码失败，或未捕获到画面"}
	var log_lines: Array = []
	var mux_exit := OS.execute(ffmpeg, PackedStringArray([
		"-hide_banner", "-loglevel", "error", "-nostdin", "-n", "-i", video,
		"-f", "f32le", "-ar", str(mix_rate), "-ac", "2", "-i", pcm,
		"-map", "0:v:0", "-map", "1:a:0", "-c:v", "copy", "-c:a", "aac",
		"-b:a", "192k", "-af", "apad", "-shortest", "-movflags", "+faststart", temporary
	]), log_lines, true)
	if mux_exit != 0:
		return {"error": "FFmpeg 音视频合成失败：%s" % str(log_lines)}
	if DirAccess.rename_absolute(temporary, output) != OK:
		return {"error": "无法保存最终 MP4"}
	DirAccess.remove_absolute(video)
	DirAccess.remove_absolute(pcm)
	return {"path": output}

func _encode_frame(frame: Image) -> PackedByteArray:
	if frame.get_size() != frame_size:
		var scale_to_fit := minf(float(frame_size.x) / frame.get_width(), float(frame_size.y) / frame.get_height())
		var scaled := Vector2i(Vector2(frame.get_size()) * scale_to_fit)
		frame.resize(scaled.x, scaled.y, Image.INTERPOLATE_BILINEAR)
		var canvas := Image.create_empty(frame_size.x, frame_size.y, false, frame.get_format())
		canvas.blit_rect(frame, Rect2i(Vector2i.ZERO, scaled), (frame_size - scaled) / 2)
		frame = canvas
	return frame.save_jpg_to_buffer(0.94)

func _write_frames(pipe: FileAccess, jpeg: PackedByteArray, count: int) -> bool:
	for i in count:
		if not pipe.store_buffer(jpeg):
			return false
	return true

func _find_ffmpeg() -> String:
	var executable := "ffmpeg.exe" if OS.get_name() == "Windows" else "ffmpeg"
	var separator := ";" if OS.get_name() == "Windows" else ":"
	for directory in OS.get_environment("PATH").split(separator, false):
		var candidate := directory.strip_edges().trim_prefix("\"").trim_suffix("\"").path_join(executable)
		if candidate.is_absolute_path() and FileAccess.file_exists(candidate):
			return candidate
	return ""

