// Audit the actual Git index, never .env or the user's local vault. Print only paths/rule names.
import {execFileSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
const root=fileURLToPath(new URL('../..',import.meta.url));
const git=(args)=>execFileSync('git',args,{cwd:root,maxBuffer:128*1024*1024});
const args=process.argv.slice(2);
if(args.length>1 || (args[0] && !/^[a-f0-9]{7,40}$/i.test(args[0]))) throw Error('Usage: node tools/qa/check-share.mjs [commit]');
const ref=args[0];
const names=git(ref?['ls-tree','-r','--name-only','-z',ref]:['ls-files','--cached','-z']).toString('utf8').split('\0').filter(Boolean);
const forbidden=/(?:^|\/)(?:\.env(?:\..*)?|\.local|\.godot|node_modules|__pycache__|\.venv|\.qa-[^/]*)(?:\/|$)|^(?:data|qa|server\/runs)(?:\/|$)|(?:^|\/)[^/]*样片(?:\/|$)|\.(?:zip|mp4|pcm|jsonl|sqlite\d*|pem|key|pfx|p12|bin)$/i;
const tests=[
 ['credential-prefix',/\b(?:sk-(?:proj-|svcacct-)?[A-Za-z0-9_-]{20,}|gh[pousr]_[A-Za-z0-9_]{20,}|github_pat_[A-Za-z0-9_]{20,}|AKIA[A-Z0-9]{16}|AIza[A-Za-z0-9_-]{30,}|xox[baprs]-[A-Za-z0-9-]{12,})\b/],
 ['private-key',/-----BEGIN (?:RSA |EC |OPENSSH |DSA |ENCRYPTED )?PRIVATE KEY-----/],
 ['auth-url',/https?:\/\/[^\s/"'@]+:[^\s/"'@]+@/i],
 ['jwt',/\beyJ[A-Za-z0-9_-]{12,}\.[A-Za-z0-9_-]{12,}\.[A-Za-z0-9_-]{12,}\b/],
 ['literal-credential',/(?:^|[\s"'])[\w.-]*(?:api[_-]?key|access[_-]?token|secret[_-]?key|password)\s*["']?\s*[:=]\s*["'][A-Za-z0-9_./+=-]{24,}["']/im],
 ['workstation-path',/\b[A-Z]:[\\/](?:Users|Ai|SteamLibrary|项目|Godot|Private)[\\/]/i]
];
const findings=[];
for(const name of names){
 if(name!=='.env.example' && forbidden.test(name)){findings.push([name,'private/generated path']);continue;}
 if(name==='tools/qa/check-share.mjs')continue;
 if(!/\.(?:js|mjs|cjs|gd|gdshader|ps1|py|json|md|cmd|godot|tscn|yaml|yml|toml|txt|example|cfg|ini|svg|import|gitignore)$/i.test(name))continue;
 const body=git(['show',ref?ref+':'+name:':'+name]).toString('utf8');
 for(const [label,re] of tests)if(re.test(body))findings.push([name,label]);
}
for(const [file,label] of findings)console.error(label+': '+file);
console.log('Audited '+names.length+' tracked paths; '+findings.length+' findings. No secret values displayed.');
process.exitCode=findings.length?1:0;
