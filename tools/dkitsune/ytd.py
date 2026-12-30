import sys,glob,os,struct
src,out,name=sys.argv[1:4];s='<?xml version="1.0" encoding="UTF-8"?>\n<TextureDictionary>\n'
import re
orig=open(sys.argv[4]).read();rn=lambda n:n.replace('BRZ_','kit_').replace('rbv3_sign',name+'_sign');orig=re.sub(r'<Name>([^<]+)</Name>',lambda m:'<Name>'+rn(m[1])+'</Name>',orig);U={m[0]:m[1] for m in re.findall(r'<Name>([^<]+)</Name>.*?<UsageFlags>([^<]+)</UsageFlags>',orig,re.S)}
for f in sorted(glob.glob(src+'/*.dds')):
    b=open(f,'rb').read(128);n=os.path.basename(f)[:-4];h,w=struct.unpack_from('<II',b,12);m=max(1,struct.unpack_from('<I',b,28)[0]);cc=b[84:88]
    fmt={b'DXT1':'D3DFMT_DXT1',b'DXT3':'D3DFMT_DXT3',b'DXT5':'D3DFMT_DXT5'}.get(cc) or re.search(r'<Name>'+re.escape(n)+r'</Name>.*?<Format>([^<]+)',orig,re.S)[1]
    s+=f'<Item><Name>{n}</Name><Unk32 value="128" /><Usage>DEFAULT</Usage><UsageFlags>{U.get(n,"X64, UNK24")}</UsageFlags><ExtraFlags value="0" /><Width value="{w}" /><Height value="{h}" /><MipLevels value="{m}" /><Format>{fmt}</Format><FileName>{n}.dds</FileName></Item>\n'
open(out,'w').write(s+'</TextureDictionary>\n')
