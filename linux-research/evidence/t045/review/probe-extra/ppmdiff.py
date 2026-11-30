# Per case: pixels differing between old-stb and new-stb images, the largest difference, and text-pixel counts.
import glob, os, sys
out = sys.argv[1]
def load(p):
    d = open(p, 'rb').read()
    parts = d.split(b'\n', 3)
    return parts[3]
for a in sorted(glob.glob(os.path.join(out, 'old-stb-*.ppm'))):
    b = a.replace('old-stb-', 'new-stb-')
    x, y = load(a), load(b)
    if len(x) != len(y):
        print(os.path.basename(a), 'size differs'); continue
    diffs = [abs(p - q) for p, q in zip(x[::3], y[::3]) if p != q]
    print('%s: %d pixels differ, max %d' % (os.path.basename(a)[8:-4], len(diffs), max(diffs) if diffs else 0))
