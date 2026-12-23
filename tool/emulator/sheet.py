import sys,zlib,struct
def load(p):
    d=open(p,'rb').read(); i=8; idat=b''
    while i<len(d):
        n=struct.unpack('>I',d[i:i+4])[0]; t=d[i+4:i+8]; c=d[i+8:i+8+n]; i+=12+n
        if t==b'IHDR': w,h,bd,ct=struct.unpack('>IIBB',c[:10])
        if t==b'IDAT': idat+=c
    bpp=4 if ct==6 else 3; raw=zlib.decompress(idat); st=w*bpp; rows=[]; prev=bytearray(st); o=0
    for y in range(h):
        f=raw[o]; r=bytearray(raw[o+1:o+1+st]); o+=st+1
        for x in range(st):
            a=r[x-bpp] if x>=bpp else 0; b=prev[x]; cc=prev[x-bpp] if x>=bpp else 0
            if f==1: r[x]=(r[x]+a)&255
            elif f==2: r[x]=(r[x]+b)&255
            elif f==3: r[x]=(r[x]+(a+b)//2)&255
            elif f==4:
                q=a+b-cc; pa,pb,pc=abs(q-a),abs(q-b),abs(q-cc)
                r[x]=(r[x]+(a if pa<=pb and pa<=pc else b if pb<=pc else cc))&255
        rows.append(r); prev=r
    return w,h,bpp,rows
out,cols,crop=sys.argv[1],int(sys.argv[2]),int(sys.argv[3])
tiles=[]
for p in sys.argv[4:]:
    w,h,bpp,rows=load(p); h=min(h,crop)
    tiles.append([b''.join(bytes(rows[y][x*bpp:x*bpp+3]) for x in range(0,w,2))+b'\xff\x00\x00' for y in range(0,h,2)])
tw=max(len(t[0]) for t in tiles); th=max(len(t) for t in tiles); img=[]
for i in range(0,len(tiles),cols):
    g=tiles[i:i+cols]
    for y in range(th):
        line=b''.join((t[y] if y<len(t) else b'').ljust(tw,b'\x88') for t in g).ljust(tw*cols,b'\x88'); img.append(line)
    img.append(b'\xff\x00\x00'*(tw*cols//3))
W=tw*cols//3
def chunk(t,c): return struct.pack('>I',len(c))+t+c+struct.pack('>I',zlib.crc32(t+c))
open(out,'wb').write(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',W,len(img),8,2,0,0,0))+chunk(b'IDAT',zlib.compress(b''.join(b'\0'+l for l in img)))+chunk(b'IEND',b''))
