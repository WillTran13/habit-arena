# Builds apple/Art/BreakPaint from Will's painted sources (break-scenes-v2, November 24, 2026).
# usage: python3 build_assets.py <sources folder> <out folder>   (then fronts.py)
# The sources: the background plates and sprite sheets made in ComfyUI (docs/BREAK_PAINT.md).
import sys, os, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from key import *
IN=os.path.join(sys.argv[1], ''); OUT=os.path.join(sys.argv[2], '')
W,H=2624,1632
man={}
def od(s): p=OUT+s+'/'; os.makedirs(p,exist_ok=True); return p
def plate(src, dst, size=(W,H), q=90):
    im=Image.open(IN+src).convert('RGB')
    if im.size!=size: im=im.resize(size, Image.LANCZOS)
    im.save(dst, quality=q, subsampling=0)
def save_sprite(img, path, maxw=None):
    if maxw and img.width>maxw: img=img.resize((maxw, round(img.height*maxw/img.width)), Image.LANCZOS)
    img.save(path, optimize=True); return img.size
def add_sheet(c,a,path,maxw=None):
    # additive art keeps black; store RGB with alpha from luminance (premult-safe for normal blend)
    save_sprite(rgba(c,a),path,maxw)

# ---- aurora
p=od('aurora'); plate('aurora_bg.jpeg',p+'plate.jpg')
for n in ['aurora_only','aurora_only_faint']:
    im=load(IN+n+'.png'); c,a=additive_alpha(im)
    img=rgba(c,a).resize((2624, round(2624*im.shape[0]/im.shape[1])), Image.LANCZOS); img.save(p+n.replace('aurora_only','curtain')+'.png',optimize=True)

# ---- shore
import shutil; shutil.rmtree(OUT+'shore',ignore_errors=True)
p=od('shore'); plate('b1.jpeg',p+'plate_a.jpg'); plate('b2.jpeg',p+'plate_b.jpg')
im=load(IN+'b_3_2.png'); c,a=key_green(im); c,a=edge_clean(c,a,1)
k=0
for bb,img in crop_sprites(c,a,grow=4,min_area=800):
    if bb[0]<=2 or bb[2]>=im.shape[1]-2: continue
    save_sprite(img,p+f'cloud{k}.png'); k+=1

# ---- petals
p=od('petals'); plate('blossom_bg.jpeg',p+'plate.jpg')
im=load(IN+'blossom_tree.png'); c,a=key_green(im); c,a=edge_clean(c,a,2)
sp=[s for s in crop_sprites(c,a,grow=2,min_area=5000) if s[0][3]-s[0][1]>200]
for i,(bb,img) in enumerate(sp): save_sprite(img,p+f'tree{i}.png')
im=load(IN+'blossom_branch_2.png'); c,a=key_green(im); c,a=edge_clean(c,a,1)
img=rgba(c,a); save_sprite(img.resize((2624, round(2624*img.height/img.width)),Image.LANCZOS),p+'branch.png')
im=load(IN+'blossom_pedals.png'); c,a=key_green(im); c,a=edge_clean(c,a,1)
for i,(bb,img) in enumerate(crop_sprites(c,a,grow=3,min_area=800)): save_sprite(img,p+f'petal{i:02d}.png',maxw=96)

# ---- hearth
p=od('hearth')
dark=load(IN+'camp_fire_bg_dark.jpeg'); lit=load(IN+'camp_fire_bg_trunk_rm.jpeg')
Image.fromarray((dark*255).astype(np.uint8)).save(p+'plate_dark.jpg',quality=90,subsampling=0)
plate('camp_fire_bg_trunk_rm.jpeg',p+'plate_lit.jpg')
im=load(IN+'camp_fire_fires_asset.png'); c,a=additive_alpha(im)
for i,(bb,img) in enumerate(crop_sprites(c,a,thr=0.08,grow=6,min_area=2000)): save_sprite(img,p+f'flame{i}.png')

# ---- dunes
p=od('dunes'); plate('dune_no_moon.jpeg',p+'plate.jpg')
im=load(IN+'dune_moon_only.png'); a0=im.max(2)
# moon: keep dark side opaque-ish inside the disc; glow additive
sp=crop_sprites(*additive_alpha(im),thr=0.05,grow=20,min_area=2000)
for i,(bb,img) in enumerate(sp): save_sprite(img,p+'moon.png')

# ---- fireflies
p=od('fireflies')
fb=Image.open(IN+'fireflies_bg.jpeg').convert('RGB'); fb.resize((W,H),Image.LANCZOS).save(p+'plate.jpg',quality=90,subsampling=0)
im=load(IN+'fireflies_fog.jpeg'); c,a=additive_alpha(im); rgba(c,a).resize((1600,round(1600*im.shape[0]/im.shape[1])),Image.LANCZOS).save(p+'fog.png',optimize=True)
im=load(IN+'fireflies_grass.png'); c,a=key_magenta(im); c,a=edge_clean(c,a,1,0.6)
# the sheet has a mist band baked into the grass: keep only the dark blades
L=c.max(2); a=a*(1-sstep(0.2,0.34,L))
# and no pink left in the blades: dark green-grey, by brightness
Lm=c.mean(2,keepdims=True); c=np.clip(Lm*np.array([0.78,1.0,0.92]),0,1)
bot=rgba(c[560:],a[560:])
for nm,img in [('grass_near',bot)]:
    bb=img.getbbox(); img=img.crop(bb); save_sprite(img.resize((2624,round(2624*img.height/img.width)),Image.LANCZOS),p+nm+'.png')
im=load(IN+'fireflies_l4.jpeg'); c,a=additive_alpha(im)
for i,(bb,img) in enumerate(crop_sprites(c,a,thr=0.05,grow=12,min_area=300)): save_sprite(img,p+f'glow{i:02d}.png',maxw=160)

# ---- snow
p=od('snow'); plate('first_snow_bg_no_cloud.jpeg',p+'plate.jpg')
cl=load(IN+'first_snow_bg.jpeg'); nc=load(IN+'first_snow_bg_no_cloud.jpeg')
d=np.abs(cl-nc).sum(2); h,w=d.shape
sky=np.zeros_like(d,bool); sky[int(0.06*h):int(0.27*h)]=True
d=ndi.gaussian_filter(d,4)
a=np.clip((d-0.035)/0.06,0,1)*sky; a=ndi.gaussian_filter(a,4)
c=np.clip(cl,0,1)
lab=crop_sprites(c,a,thr=0.2,grow=30,min_area=20000,pad=30)
for i,(bb,img) in enumerate(lab): save_sprite(img,p+f'cloud{i}.png'); man.setdefault('snow_clouds',[]).append([bb[0]/w,bb[1]/h,bb[2]/w,bb[3]/h])
im=load(IN+'snow_trees.jpeg'); c,a=key_green(im); c,a=edge_clean(c,a,2)
for i,(bb,img) in enumerate(crop_sprites(c,a,grow=2,min_area=5000)): save_sprite(img,p+f'pines{i}.png',maxw=900)

# ---- deep
p=od('deep'); plate('sea_background.jpeg',p+'plate.jpg')
im=load(IN+'jellyfish_narrow.jpeg'); c,a=additive_alpha(im)
sp=crop_sprites(c,a,thr=0.04,grow=30,min_area=5000); bb,img=max(sp,key=lambda s:s[1].width*s[1].height)
save_sprite(img,p+'jelly.png',maxw=900)
# bell bottom row (for the warp): row where width of alpha shrinks
aa=np.asarray(img)[...,3]/255.; widths=(aa>0.3).sum(1); top=np.argmax(widths>5)
bellrow=top+np.argmax(widths[top:]) ; man['deep_jelly_bell']=float(bellrow/img.height)
im=load(IN+'kelp.jpeg'); c,a=key_magenta(im); c,a=edge_clean(c,a,1)
for i,(bb,img) in enumerate(crop_sprites(c,a,grow=4,min_area=5000)): save_sprite(img,p+f'kelp{i}.png',maxw=520)

# ---- koi
p=od('koi'); plate('koi_pond_bg.jpeg',p+'plate.jpg')
for n,src in [('koi_gold','koi_yellow.jpeg'),('koi_kohaku','r_a_w_koi.jpeg')]:
    im=load(IN+src); c,a=key_magenta(im,neutral=False); c,a=edge_clean(c,a,2)
    bb,img=max(crop_sprites(c,a,grow=4,min_area=5000),key=lambda s:s[1].width*s[1].height); save_sprite(img,p+n+'.png',maxw=420)

# ---- rain
p=od('rain'); plate('rain_city_only.jpeg',p+'city.jpg')
im=load(IN+'rain_window_only.jpeg'); c,a=key_magenta(im,0.10,0.35); c,a=edge_clean(c,a,1,0.6)
rgba(c,a).save(p+'window.png',optimize=True)
gm=1-a; ys,xs=np.where(gm>0.5); man['rain_glass']=[xs.min()/im.shape[1],ys.min()/im.shape[0],xs.max()/im.shape[1],ys.max()/im.shape[0]]
json.dump(man,open(OUT+'manifest.json','w'),indent=1)
print(json.dumps(man,indent=1))

# Each scene holds all the art it draws: the koi pond's floating petals and the aurora's mist are
# copies of the petals' and the fireflies' own (then fronts.py, lights.py; thumbs.py after breakshots).
import shutil
for n in [3, 8, 13, 18, 23, 4]: shutil.copyfile(OUT+'petals/petal%02d.png'%n, OUT+'koi/petal%02d.png'%n)
shutil.copyfile(OUT+'fireflies/fog.png', OUT+'aurora/mist.png')
