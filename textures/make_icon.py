"""Draws icon.png and icon.ico: the ship of the loading screen, on a dark tile."""
import sys
from PIL import Image, ImageDraw, ImageFilter
HULL=[(0,-1),(.13,-.74),(.2,-.32),(.2,-.06),(.74,.34),(.74,.6),(.22,.5),(.27,.74),(0,.74)]
GLASS=[(0,-.64),(.075,-.42),(.075,-.24),(0,-.16)]
FLAME=[(.15,.82),(0,1.12)]
def both(p): return p+[(-x,y) for x,y in reversed(p)]
def draw(n):
    S=4; N=n*S; small=n<=48
    im=Image.new("RGBA",(N,N)); d=ImageDraw.Draw(im)
    m=0 if small else N*.03
    d.rounded_rectangle((m,m,N-1-m,N-1-m),N*.2,fill=(13,20,30,255),outline=(74,100,126,255),width=max(S,int(N*.014)))
    k=N*(.41 if small else .37); at=lambda ps:[(N/2+x*k*(1.12 if small else 1),N*.485+y*k) for x,y in ps]
    if not small:
        for x,y,r in ((.2,.24,.009),(.79,.2,.012),(.85,.46,.007),(.14,.5,.007),(.27,.85,.009),(.75,.83,.007)):
            d.ellipse((N*(x-r),N*(y-r),N*(x+r),N*(y+r)),fill=(170,190,210,255))
    w=int(N*(.05 if small else .026))
    glow=Image.new("RGBA",(N,N)); g=ImageDraw.Draw(glow)
    g.polygon(at(both(FLAME)),fill=(255,150,40,255))
    im.alpha_composite(glow.filter(ImageFilter.GaussianBlur(N*.03)))
    d=ImageDraw.Draw(im)
    d.polygon(at(both(FLAME)),fill=(255,194,56,255))
    h=at(both(HULL)); d.polygon(h,fill=(52,72,94,255))
    d.line(h+h[:2],fill=(230,237,245,255),width=w,joint="curve")
    if not small:
        for s in (1,-1):
            d.line(at([(s*.74,.02),(s*.74,.6)]),fill=(230,237,245,255),width=w)
            d.line(at([(s*.2,.2),(s*.2,.5)]),fill=(140,165,190,255),width=w//2)
    d.polygon(at(both(GLASS)),fill=(255,194,56,255))
    return im.resize((n,n),Image.LANCZOS)
out=sys.argv[1]
draw(256).save(out+"/icon.png")
sizes=[16,24,32,48,64,128,256]; ims=[draw(n) for n in sizes]
ims[-1].save(out+"/icon.ico",sizes=[(n,n) for n in sizes],append_images=ims[:-1])
sheet=Image.new("RGB",(620,270),(90,120,150)); x=5
for i in reversed(ims): sheet.paste(i,(x,5),i); x+=i.width+8
sheet.save("/tmp/w/sheet.png")
