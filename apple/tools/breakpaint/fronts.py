import numpy as np, os
from PIL import Image
from scipy import ndimage as ndi
# The front layers (what stands in front of the moving art): masks from the layer cuts of the
# first painted references (apple/Art/BreakScenes/<scene>/cut), which line up with the new plates,
# applied to the new plates. usage: python3 fronts.py <BreakScenes folder> <BreakPaint folder>
import sys, os
OLD=os.path.join(sys.argv[1], ''); NEW=os.path.join(sys.argv[2], '')
W,H=2624,1632
def alpha(scene,names):
    a=None
    for n in names:
        x=np.asarray(Image.open(OLD+scene+'/cut/'+n).convert('RGBA').resize((W,H),Image.LANCZOS))[...,3]/255.
        a=x if a is None else np.maximum(a,x)
    return a
def front(scene,plate,names,out,erode=0):
    a=alpha(scene,names)
    if erode: a=ndi.grey_erosion(a,size=(erode,erode))
    p=np.asarray(Image.open(NEW+scene+'/'+plate).convert('RGB')).copy()
    p[a==0]=0   # nothing to keep where it is clear: smaller files
    Image.fromarray(np.dstack([p,(a*255).astype(np.uint8)]),'RGBA').save(NEW+scene+'/'+out,optimize=True)
    return a
front('aurora','plate.jpg',['20_land_mountains_lake.png'],'land.png')
front('aurora','plate.jpg',['30_near_trees_rocks.png'],'near.png')
a=alpha('aurora',['25_lake_with_reflection.png'])
Image.fromarray(np.dstack([np.full(a.shape+(3,),255,np.uint8),(a*255).astype(np.uint8)]),'RGBA').save(NEW+'aurora/lake_mask.png',optimize=True)
front('deep','plate.jpg',['30_near_rocks_coral_no_kelp.png'],'near.png')
front('koi','plate.jpg',['20_lilypads_lotus.png','30_near_rocks_leaves.png'],'pads.png')
front('dunes','plate.jpg',['20_land_dunes.png'],'land.png')
front('petals','plate.jpg',['30_hedges.png'],'hedges.png')
