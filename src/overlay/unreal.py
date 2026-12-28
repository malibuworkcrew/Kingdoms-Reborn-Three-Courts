"""Kingdoms Reborn Three Courts. PAK v9 and optimized localization resources."""
import hashlib, io, struct, zlib

def pack(fmt,*args): return struct.pack('<'+fmt,*args)
def int4(i): return pack('i', i)
def fstring(s):
    try:
        raw = s.encode('ascii') + bytes(1)
        return int4(len(raw)) + raw
    except UnicodeEncodeError:
        raw = s.encode('utf-16le') + bytes(2)
        return int4(-(len(raw)//2)) + raw
def crc(s): return zlib.crc32(s.encode('utf-32le'))

class R(io.BytesIO):
 def get(self,fmt):return struct.unpack('<'+fmt,self.read(struct.calcsize('<'+fmt)))
 def i(self):return self.get('i')[0]
 def s(self):
    n=self.i()
    if n<0:return self.read(-n*2).decode('utf-16le')[:-1]
    return self.read(n).decode('utf-8')[:-1]
class Pak:
 def __init__(self,file):
    f=self.f=open(file,'rb')
    f.seek(-222,2); self.footer=f.read(222)
    magic,v,o,size,h=struct.unpack_from('<IIQQ20s',self.footer,17)
    assert magic==0x5a6f12e1 and v==9 and self.footer[16]==0
    f.seek(o); data=f.read(size); assert hashlib.sha1(data).digest()==h
    r=R(data)
    self.mount=r.s()
    self.d={}
    for _ in range(r.i()):
        nm=r.s()
        start=r.tell()
        pos,cmp,unc,method,h=r.get('qqqi20s')
        blocks=[r.get('qq') for j in range(r.i())] if method else []
        flags,bs=r.get('BI')
        self.d[nm]=(pos,cmp,unc,method,h,blocks,flags,bs,r.tell()-start)
    assert r.tell()==size,(r.tell(),size)
 def read(self,key):
    f=self.f
    pos,cmp,unc,method,h,blocks,flags,bs,skip=self.d[key]
    assert not flags and method<=1
    f.seek(pos+skip)
    raw=f.read(cmp)
    assert hashlib.sha1(raw).digest()==h
    result=b''.join(zlib.decompress(raw[a-skip:b-skip]) for a,b in blocks) if method else raw
    assert len(result)==unc
    return result

def cook(strings):
 count=sum(map(len,strings.values()))
 keys=pack('II',count,len(strings));lookup=[]
 for namespace,group in strings.items():
    keys+=pack('I',crc(namespace))+fstring(namespace)+int4(len(group))
    for k,(h,text) in group.items():
        keys+=pack('I',crc(k))+fstring(k)+pack('II',h,len(lookup))
        lookup.append(fstring(text)+int4(1))
 return bytes.fromhex('0e147475674a03fc4a15909dc3377f1b02')+pack('q',25+len(keys))+keys+int4(count)+b''.join(lookup)
def parse(b):
 r=R(b);r.seek(17);offset=r.get('q')[0];count=r.i()
 def readkey():
    h=r.get('I')[0];k=r.s();assert crc(k)==h;return k
 out={}
 for _ in range(r.i()):
    ns=readkey();out[ns]={}
    for _ in range(r.i()):
        k=readkey();h,index=r.get('II');out[ns][k]=(h,index)
 assert r.tell()==offset
 assert sum(map(len,out.values()))==count
 table=[(r.s(),r.i()) for _ in range(r.i())]
 assert not r.read()
 return {ns:{k:(h,table[j][0]) for k,(h,j) in group.items()} for ns,group in out.items()}
def pakfile(files):
 idx=fstring('../../../')+int4(len(files));body=bytearray()
 for name,data in files.items():
    common=pack('qqi20sBI',len(data),len(data),0,hashlib.sha1(data).digest(),0,0)
    idx+=fstring(name)+pack('q',len(body))+common
    body+=pack('q',0)+common+data
 return bytes(body)+idx+bytes(17)+pack('IIqq20s',0x5a6f12e1,9,len(body),len(idx),hashlib.sha1(idx).digest())+b'\0Zlib'+bytes(156)
