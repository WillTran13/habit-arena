# Keying helpers for the painted break scenes (build_assets.py): green or magenta screens,
# black-background light art, sprite sheets cut into sprites, clean edges.
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

def load(p): return np.asarray(Image.open(p).convert('RGB')).astype(np.float32)/255

def sstep(a,b,x): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)

def key_green(im, lo=0.06, hi=0.22):
    r,g,b=im[...,0],im[...,1],im[...,2]
    spill=g-np.maximum(r,b)
    a=1-sstep(lo,hi,spill)
    return unmix(im,a,bgcol(im,spill>hi)),a

def key_magenta(im, lo=0.08, hi=0.30, neutral=True):
    r,g,b=im[...,0],im[...,1],im[...,2]
    spill=np.minimum(r,b)-g
    a=1-sstep(lo,hi,spill)
    out=unmix(im,a,bgcol(im,spill>hi))
    if not neutral: return out,a
    r,g,b=out[...,0],out[...,1],out[...,2]
    out[...,0]=np.minimum(r,g*1.15+0.03); out[...,2]=np.minimum(b,g*1.25+0.03)
    return out,a

def additive_alpha(im):
    """Black-background art: return (straight color, alpha) so that over-blend ~ screen."""
    a=np.clip(im.max(2)*1.0,0,1)
    a=np.clip((a-0.02)/0.98,0,1)
    c=np.where(a[...,None]>1e-3, im/np.maximum(a[...,None],1e-3),0)
    return np.clip(c,0,1),a

def rgba(c,a):
    return Image.fromarray(np.dstack([np.clip(c,0,1),np.clip(a,0,1)])[...,:4].__mul__(255).round().astype(np.uint8),'RGBA')

def components(a, thr=0.3, grow=8, min_area=2000):
    m=ndi.binary_dilation(a>thr, iterations=grow)
    lab,n=ndi.label(m); out=[]
    for i,sl in enumerate(ndi.find_objects(lab)):
        if sl is None: continue
        area=(lab[sl]==i+1).sum()
        if area<min_area: continue
        out.append((sl, lab==i+1))
    out.sort(key=lambda s:(s[0][0].start//200, s[0][1].start))
    return out

def crop_sprites(c,a,thr=0.3,grow=8,min_area=2000,pad=6):
    res=[]
    for sl,mask in components(a,thr,grow,min_area):
        y0=max(sl[0].start-pad,0); y1=min(sl[0].stop+pad,a.shape[0]); x0=max(sl[1].start-pad,0); x1=min(sl[1].stop+pad,a.shape[1])
        aa=(a*mask)[y0:y1,x0:x1]; res.append(((x0,y0,x1,y1), rgba(c[y0:y1,x0:x1], aa)))
    return res

def bgcol(im,mask):
    return np.median(im[mask],axis=0)

def unmix(im,a,bg):
    aa=np.maximum(a,0.05)[...,None]
    c=(im-(1-aa)*bg[None,None,:])/aa
    return np.clip(c,0,1)

def edge_clean(c,a,px=2,soft=1.0):
    """Pull the edge in by px and take edge colours from the nearest solid interior pixel."""
    inner=ndi.binary_erosion(a>0.98, iterations=px+1)
    if inner.sum()==0: return c,a
    _,(iy,ix)=ndi.distance_transform_edt(~inner, return_indices=True)
    c2=np.where(inner[...,None], c, c[iy,ix])
    a2=ndi.grey_erosion(a, size=(2*px+1,2*px+1))
    a2=ndi.gaussian_filter(a2, soft)
    return c2, np.minimum(a2,a)
