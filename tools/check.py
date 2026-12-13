#!/usr/bin/env python3
"""Check the install manifest, XML, Lua 5.1 syntax and public-API regressions."""
from pathlib import Path
import os
import subprocess
import sys
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
os.chdir(ROOT)
addon = ROOT / 'PahnsCodex'
toc = addon / 'PahnsCodex.toc'
manifest = [line.strip() for line in toc.read_text().splitlines()
            if line.strip() and not line.startswith('#')]
if len(manifest) != len({entry.replace('\\','/').casefold() for entry in manifest}):
    raise SystemExit('Duplicate manifest entries')
for entry in manifest:
    path = (addon / entry.replace('\\', '/')).resolve()
    if not path.is_relative_to(addon.resolve()) or not path.is_file():
        raise SystemExit(f'Missing manifest file: {entry}')
for path in addon.rglob('*.xml'):
    ET.parse(path)
try:
    from lupa.lua51 import LuaRuntime
except ImportError:
    raise SystemExit('Lua 5.1 checks require lupa: python3 -m pip install lupa')
runtime = LuaRuntime(unpack_returned_tuples=True)
compile_lua = runtime.eval('function(path) local fn,err=loadfile(path); return fn ~= nil,err end')
lua_paths = sorted(addon.rglob('*.lua'))
loaded_lua = {entry.replace('\\', '/') for entry in manifest if entry.lower().endswith('.lua')}
for path in addon.rglob('*.xml'):
    for element in ET.parse(path).iter():
        if element.tag.rsplit('}', 1)[-1] == 'Script' and element.get('file'):
            script = (path.parent / element.get('file').replace('\\', '/')).resolve().relative_to(addon).as_posix()
            if script.casefold() in {entry.casefold() for entry in loaded_lua}:
                raise SystemExit(f'Duplicate script in manifest/XML: {script}')
            loaded_lua.add(script)
unloaded = [path.relative_to(addon).as_posix() for path in lua_paths
            if path.relative_to(addon).as_posix() not in loaded_lua]
if unloaded:
    raise SystemExit('Lua files absent from manifest/XML: ' + ', '.join(unloaded))
for path in lua_paths:
    ok, error = compile_lua(str(path))
    if not ok:
        raise SystemExit(f'{path.name}: {error}')
print(f'Manifest: {len(manifest)} files; XML and {len(lua_paths)} Lua 5.1 files valid.', flush=True)
for path in sorted((ROOT / 'tests').glob('test_*.lua')):
    test_runtime = LuaRuntime(unpack_returned_tuples=True)
    test_runtime.execute(f'assert(loadfile({str(path)!r}))()')
for path in sorted((ROOT / 'tests').glob('test_*.py')):
    subprocess.run([sys.executable, str(path)], check=True, cwd=ROOT)
