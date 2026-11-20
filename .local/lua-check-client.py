import json, subprocess, sys

cmd = [r'C:\Users\Admin\.taptap-maker\lua-lsp-venv\Scripts\maker-lua-lsp.exe', '--mode', 'watch', '--path', r'D:\CodeProjects\FengShen\scripts', '--output-dir', r'D:\CodeProjects\FengShen\.local\lua-check']
p = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, encoding='utf-8')
def send(data):
    p.stdin.write(json.dumps(data, ensure_ascii=True)+'\n'); p.stdin.flush()
def receive():
    line=p.stdout.readline()
    if not line: raise RuntimeError('LSP exited: '+p.stderr.read()[-3000:])
    return json.loads(line)
try:
    send({'jsonrpc':'2.0','id':1,'method':'initialize','params':{'protocolVersion':'2025-03-26','capabilities':{},'clientInfo':{'name':'local-check','version':'1'}}})
    receive()
    send({'jsonrpc':'2.0','method':'notifications/initialized'})
    send({'jsonrpc':'2.0','id':2,'method':'tools/call','params':{'name':'lua_lsp','arguments':{'method':'textDocument/diagnostic','params':{'severity':1},'page':1,'page_size':100,'page_max_bytes':100000}}})
    response=receive()
    print(json.dumps(response,ensure_ascii=False))
finally:
    p.terminate()
