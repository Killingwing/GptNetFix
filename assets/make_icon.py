from PIL import Image, ImageDraw, ImageFilter
import numpy as np, math, os
from pathlib import Path
ASSETS_DIR = Path(__file__).resolve().parent
S=1024
# ---------- background: deep navy -> electric indigo -> teal ----------
y,x=np.mgrid[0:S,0:S].astype(np.float32)/(S-1)
t=np.clip(0.58*x+0.42*y,0,1)
stops=[(0.0,(7,16,52)),(0.38,(12,29,111)),(0.72,(16,70,186)),(1.0,(4,150,158))]
arr=np.zeros((S,S,3),dtype=np.float32)
for i in range(len(stops)-1):
    p0,c0=stops[i]; p1,c1=stops[i+1]; w=np.clip((t-p0)/(p1-p0),0,1); m=(t>=p0)&(t<=p1)
    for k in range(3): arr[:,:,k]=np.where(m,c0[k]+(c1[k]-c0[k])*w,arr[:,:,k])
# soft radial glow behind monogram
cx,cy=0.42,0.42
r=np.sqrt((x-cx)**2+(y-cy)**2)/0.78
glow=np.clip(1-r,0,1)**2
arr=arr+glow[:,:,None]*np.array([18,50,70],dtype=np.float32)
arr=np.clip(arr,0,255).astype(np.uint8)
bg=Image.fromarray(arr,'RGB').convert('RGBA')
# rounded mask
mask=Image.new('L',(S,S),0); ImageDraw.Draw(mask).rounded_rectangle([36,36,S-36,S-36],radius=222,fill=255)
out=Image.new('RGBA',(S,S),(0,0,0,0)); out.paste(bg,(0,0),mask)
d=ImageDraw.Draw(out)
# subtle rim light
for r,w,a in [(226,5,90),(220,2,50)]:
    pass
rim=Image.new('RGBA',(S,S),(0,0,0,0)); rd=ImageDraw.Draw(rim)
rd.rounded_rectangle([42,42,S-42,S-42],radius=216,outline=(190,230,255,120),width=4)
rd.rounded_rectangle([58,58,S-58,S-58],radius=202,outline=(120,220,255,35),width=2)
out=Image.alpha_composite(out,rim)
# ---------- helpers ----------
def grad_color(t, stops):
    t=np.clip(t,0,1)
    out=np.zeros(t.shape+(3,),dtype=np.float32)
    for i in range(len(stops)-1):
        p0,c0=stops[i]; p1,c1=stops[i+1]; w=np.clip((t-p0)/(p1-p0),0,1); m=(t>=p0)&(t<=p1)
        for k in range(3): out[:,:,k]=np.where(m,c0[k]+(c1[k]-c0[k])*w,out[:,:,k])
    return out
def layer_from_mask(mask, colors, opacity=1.0):
    a=np.array(mask,dtype=np.float32)/255.0
    rgba=np.zeros((S,S,4),dtype=np.uint8)
    rgba[:,:,:3]=np.clip(colors,0,255).astype(np.uint8)
    rgba[:,:,3]=np.clip(a*255*opacity,0,255).astype(np.uint8)
    return Image.fromarray(rgba,'RGBA')
def add_glow(base, mask, color, radius, strength=0.7):
    shadow=mask.filter(ImageFilter.GaussianBlur(radius))
    lay=layer_from_mask(shadow,np.broadcast_to(np.array(color,dtype=np.float32),(S,S,3)),strength)
    return Image.alpha_composite(base,lay)
Y,X=np.mgrid[0:S,0:S].astype(np.float32)/(S-1)
# ---------- G mask ----------
G=Image.new('L',(S,S),0); gd=ImageDraw.Draw(G)
gx,gy,R,sw=418,512,246,104
bbox=[gx-R,gy-R,gx+R,gy+R]
gd.arc(bbox,start=37,end=326,fill=255,width=sw)
# rounded caps at arc endpoints
for ang in (37,326):
    rad=math.radians(ang); px=gx+R*math.cos(rad); py=gy+R*math.sin(rad); rr=sw/2
    gd.ellipse([px-rr,py-rr,px+rr,py+rr],fill=255)
# horizontal bar of G
x1,y1,x2=418,512,706
rr=sw/2
gd.line([(x1,y1),(x2,y1)],fill=255,width=sw)
gd.ellipse([x2-rr,y1-rr,x2+rr,y1+rr],fill=255)
gd.ellipse([x1-rr,y1-rr,x1+rr,y1+rr],fill=255)
# ---------- N mask ----------
N=Image.new('L',(S,S),0); nd=ImageDraw.Draw(N)
nw=88; nr=nw/2
def stroke(draw,pts,w):
    draw.line(pts,fill=255,width=w,joint='curve')
    r=w/2
    for px,py in pts:
        draw.ellipse([px-r,py-r,px+r,py+r],fill=255)
stroke(nd,[(650,770),(650,264)],nw)
stroke(nd,[(650,274),(852,766)],nw)
stroke(nd,[(852,770),(852,264)],nw)
# gradients: G mint -> ice blue; N amber -> coral pink
gcolors=grad_color(0.72*X+0.28*Y,[(0.0,(111,255,224)),(0.45,(80,216,255)),(1.0,(176,230,255))])
ncolors=grad_color(0.65*X+0.35*Y,[(0.0,(255,232,128)),(0.45,(255,180,90)),(1.0,(255,127,132))])
# glow
out=add_glow(out,G,(40,230,220),28,0.55)
out=add_glow(out,N,(255,156,88),26,0.50)
out=Image.alpha_composite(out,layer_from_mask(G,gcolors))
out=Image.alpha_composite(out,layer_from_mask(N,ncolors))
# bright interlock highlight where N left stem overlaps G: subtle warm-white line
hl=Image.new('RGBA',(S,S),(0,0,0,0)); hd=ImageDraw.Draw(hl)
# inner highlights along G arc top and right stem edge for glassiness
hd.arc([gx-R+30,gy-R+30,gx+R-30,gy+R-30],start=195,end=300,fill=(255,255,255,90),width=10)
hd.line([(804,300),(804,640)],fill=(255,255,255,60),width=8)
out=Image.alpha_composite(out,hl)
# downsample with LANCZOS and save preview/ICO
preview=out.resize((512,512),Image.Resampling.LANCZOS)
preview.save(ASSETS_DIR / 'GptNetFix-preview.png')
sizes=[(256,256),(128,128),(64,64),(48,48),(32,32),(24,24),(16,16)]
out.resize((1024,1024),Image.Resampling.LANCZOS).save(ASSETS_DIR / 'GptNetFix.ico',format='ICO',sizes=sizes)
print('saved',os.path.getsize(ASSETS_DIR / 'GptNetFix.ico'))
