#!/usr/bin/env python3
"""Encode the original transparent navigation sprites; no runtime conversion."""
from pathlib import Path
import argparse
import hashlib
import json
import struct
import subprocess
import tempfile

ROOT=Path(__file__).resolve().parents[1]
MANIFEST=Path('tools/navigation_assets_manifest.json')
HEADER=struct.Struct('<4sI4BII16I16I')
OFFSET=HEADER.size+1024
SIZE=256
NAMES=('DirectionArrow',)

def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()

def check_blp(data):
    if len(data)<OFFSET:raise ValueError('Truncated navigation texture')
    values=HEADER.unpack_from(data)
    if values[:8]!=(b'BLP2',1,2,8,7,1,SIZE,SIZE):raise ValueError('Expected alpha BLP2 DXT5')
    offsets,lengths=values[8:24],values[24:40]
    offset,size,levels=OFFSET,SIZE,0
    while True:
        length=max(1,(size+3)//4)**2*16
        if offsets[levels]!=offset or lengths[levels]!=length:raise ValueError('Invalid navigation mip chain')
        offset+=length;levels+=1
        if size==1:break
        size//=2
    if any(offsets[levels:])or any(lengths[levels:])or offset!=len(data):raise ValueError('Unexpected navigation texture data')
    return {'width':SIZE,'height':SIZE,'mip_levels':levels,'file_bytes':len(data),'texture_bytes':len(data)-OFFSET}

def validate_assets(root=ROOT):
    manifest=json.loads((root/MANIFEST).read_text())
    if manifest['kind']!='original-generated-navigation-sprites' or [a['name']for a in manifest['assets']]!=list(NAMES):
        raise ValueError('Unexpected navigation asset set')
    allowed=set()
    for asset in manifest['assets']:
        if asset['source']!='artwork/navigation/'+asset['name']+'.png' or asset['runtime']!='PahnsCodex/Media/Navigation/'+asset['name']+'.blp':
            raise ValueError('Unexpected navigation asset path')
        for key in ('source','runtime'):
            path=root/asset[key]
            if sha(path)!=asset[key+'_sha256']:raise ValueError('Navigation image hash mismatch')
            allowed.add(path.resolve())
        if check_blp((root/asset['runtime']).read_bytes())!=asset['texture']:raise ValueError('Navigation texture metadata mismatch')
    return manifest,allowed

def build():
    assets=[]
    with tempfile.TemporaryDirectory() as directory:
        for name in NAMES:
            source=ROOT/'artwork/navigation'/(name+'.png')
            runtime=ROOT/'PahnsCodex/Media/Navigation'/(name+'.blp');runtime.parent.mkdir(parents=True,exist_ok=True)
            dds=Path(directory)/(name+'.dds')
            subprocess.run(['magick','-limit','thread','2','-seed','42',str(source),'-resize','256x256',
                '-gravity','center','-background','none','-extent','256x256','-alpha','on','-strip',
                '-define','dds:compression=dxt5','-define','dds:cluster-fit=true',str(dds)],check=True)
            data=dds.read_bytes()
            if data[:4]!=b'DDS 'or data[84:88]!=b'DXT5'or struct.unpack_from('<II',data,12)!=(SIZE,SIZE):
                raise ValueError('Unexpected DDS output')
            offsets,lengths=[],[];offset,size=OFFSET,SIZE
            while True:
                length=max(1,(size+3)//4)**2*16
                offsets.append(offset);lengths.append(length);offset+=length
                if size==1:break
                size//=2
            padding=[0]*(16-len(offsets))
            header=HEADER.pack(b'BLP2',1,2,8,7,1,SIZE,SIZE,*(offsets+padding),*(lengths+padding))
            runtime.write_bytes(header+bytes(1024)+data[128:])
            assets.append({'name':name,'source':source.relative_to(ROOT).as_posix(),'source_sha256':sha(source),
                'runtime':runtime.relative_to(ROOT).as_posix(),'runtime_sha256':sha(runtime),'texture':check_blp(runtime.read_bytes())})
    manifest={'kind':'original-generated-navigation-sprites','version':1,'generation':'built-in image generation',
        'runtime_format':'BLP2-DXT5 alpha with complete mipmaps','assets':assets}
    (ROOT/MANIFEST).write_text(json.dumps(manifest,indent=2)+'\n')
    return manifest

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--build',action='store_true');args=parser.parse_args()
    manifest=build() if args.build else validate_assets()[0]
    print(json.dumps({a['name']:a['texture']for a in manifest['assets']},indent=2))
