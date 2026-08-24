from PIL import Image
import re
import glob

files = glob.glob('./ui/images/*.c')

for c_file in files:
    try:
        with open(c_file, 'r') as f:
            source = f.read()

        s_idx = source.index('{')
        e_idx = source.index('}')
        data = [int(x.strip(), 16) for x in source[s_idx+1:e_idx].split(',') if '0x' in x]
        
        w_match = re.search(r'\.header\.w\s*=\s*(\d+)', source)
        h_match = re.search(r'\.header\.h\s*=\s*(\d+)', source)
        if not w_match or not h_match:
            print(f"Could not find dimensions in {c_file}")
            continue

        w = int(w_match.group(1))
        h = int(h_match.group(1))
        raw_bytes = bytes(data)
        
        bpp = len(raw_bytes) // (w * h)
        if bpp == 4:
            img = Image.frombuffer('RGBA', (w, h), raw_bytes, 'raw', 'BGRA', 0, 1)
        elif bpp == 3:
            img = Image.frombuffer('RGB', (w, h), raw_bytes, 'raw', 'BGR', 0, 1)
        elif bpp == 2:
            img = Image.frombuffer('RGB', (w, h), raw_bytes, 'raw', 'BGR;16', 0, 1)
        else:
            print(f"Unknown bpp {bpp} in {c_file}")
            continue

        out_name = c_file.replace('.c', '.png')
        img.save(out_name)
        print(f"Extracted {out_name} (bpp={bpp})")
    except Exception as e:
        print(f"Failed on {c_file}: {e}")
