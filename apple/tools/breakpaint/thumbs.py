# Preview pictures for Settings > Break screen: there PaintedScenes draws each scene's thumb.jpg,
# not the moving scene (ten scenes' art at once would be over a gigabyte decoded). Made from
# ./build.sh breakshots (each scene at 163 s), 576 x 360. Run it again when a scene changes.
# usage: python3 thumbs.py <build-output/breakshots> <apple/Art/BreakPaint>
import os
import sys
from PIL import Image

shots, out = sys.argv[1], sys.argv[2]
for theme in ['petals', 'shore', 'rain', 'aurora', 'fireflies', 'deep', 'dunes', 'koi', 'hearth', 'snow']:
    im = Image.open(os.path.join(shots, f'break-{theme}-163.png')).convert('RGB')
    im.resize((576, 360), Image.LANCZOS).save(os.path.join(out, theme, 'thumb.jpg'), quality=88)
    print(theme, 'ok')
