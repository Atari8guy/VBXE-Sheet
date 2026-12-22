import sys, os
from PIL import Image
src = sys.argv[1]
os.makedirs(os.path.join(src, 'crop'), exist_ok=True)
for f in sorted(os.listdir(src)):
    if f.endswith('.png'):
        Image.open(os.path.join(src, f)).crop((0, 48, 1280, 432)).save(os.path.join(src, 'crop', f))
print('cropped', src)
