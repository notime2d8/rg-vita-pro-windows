# Azahar 2127.1.1 (tordona MSVC arm64): MSVC emitted `fmov hN, wM` (ARMv8.2 FP16) for 10 byte popcounts.
# The input registers hold zero-extended bytes, so `fmov sN, wM` (ARMv8.0) gives the same result.
import sys,struct,hashlib
p=sys.argv[1]; b=bytearray(open(p,'rb').read())
pe=struct.unpack_from('<I',b,0x3c)[0]; ns=struct.unpack_from('<H',b,pe+6)[0]; osz=struct.unpack_from('<H',b,pe+20)[0]
base=struct.unpack_from('<Q',b,pe+24+24)[0]; sec=pe+24+osz
def off(va):
    va-=base
    for i in range(ns):
        o=sec+40*i; vs,vaddr,rs,rp=struct.unpack_from('<IIII',b,o+8)
        if vaddr<=va<vaddr+vs: return rp+va-vaddr
VAS=[0x14041f094,0x14041f2a4,0x14041f94c,0x14041faec,0x14041fcd4,0x14042068c,0x14042084c,0x1404218c8,0x1404230b8,0x14077abd4]
for va in VAS:
    f=off(va); w=struct.unpack_from('<I',b,f)[0]
    if w&0xFFFFFC00==0x1E270000: print(hex(va),'already patched'); continue
    assert w&0xFFFFFC00==0x1EE70000,(hex(va),hex(w))
    struct.pack_into('<I',b,f,w^0x00C00000)
open(p,'wb').write(b); print('sha256',hashlib.sha256(b).hexdigest())
