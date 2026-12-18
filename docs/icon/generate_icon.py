import sys
from PIL import Image, ImageDraw
S=4; N=1024*S
def render(bg, fg, path, gray=False, transparent=False):
    im=Image.new("RGB",(N,N),bg); d=ImageDraw.Draw(im)
    c=N//2
    r=215*S; rc=250*S
    pts=[(0,0),(N,0),(0,N),(N,N),(c,c)]
    for (x,y) in pts:
        rad = rc if (x,y)==(c,c) else r
        d.ellipse([x-rad,y-rad,x+rad,y+rad],fill=fg)
    # inner ring cut in the centre disc and corner discs: concentric Delft rosette
    for (x,y) in pts:
        rad = rc if (x,y)==(c,c) else r
        ri=int(rad*0.68); w=int(rad*0.07)
        d.ellipse([x-ri,y-ri,x+ri,y+ri],outline=bg,width=w)
    g=16*S
    d.rectangle([c-g//2,c-rc,c+g//2,c+rc],fill=bg)
    d.rectangle([c-rc,c-g//2,c+rc,c+g//2],fill=bg)
    im=im.resize((1024,1024),Image.LANCZOS)
    if gray: im=im.convert("L").convert("RGB")
    im.save(path)
out=sys.argv[1]  # usage: python3 generate_icon.py <dir> -> light/dark/tinted.png
render((0xFB,0xFA,0xF7),(0x23,0x40,0xA0),out+"/light.png")
render((0x0B,0x10,0x22),(0x7B,0x97,0xF0),out+"/dark.png")
# tinted: greyscale on black; system applies the tint
render((0,0,0),(0xE6,0xE6,0xE6),out+"/tinted.png")
