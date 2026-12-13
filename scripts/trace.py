"""Render scalar signals from the first write in Icarus's 1 ps VCD."""
from pathlib import Path

names = 'clk wvalid awvalid psel penable pready bvalid bready'.split()
ids, traces = {}, {n: [] for n in names}
t = 0
for line in Path('build/soc.vcd').open():
    line = line.strip()
    if line.startswith('$var'):
        _, _, width, key, name, *_ = line.split()
        if name in names and width == '1':
            ids[key] = name
    elif line.startswith('#'):
        t = int(line[1:]) / 1000
        if t > 170:
            break
    elif line[:1] in ('0', '1') and line[1:] in ids:
        traces[ids[line[1:]]].append((t, int(line[0])))

svg = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1060 404">',
       '<rect width="1060" height="404" fill="#101c30"/>',
       '<g font-family="monospace" font-size="16" fill="#e0eafa">']
def x(ns):
    return 120 + (ns-30)*6.5

for start,end,label,color in [(75,85,'Setup','#286782'),(85,105,'Wait ×2','#88541e'),
                              (105,115,'Done','#186252'),(115,155,'B blocked','#494881')]:
    svg.append(f'<rect x="{x(start)}" width="{x(end)-x(start)}" height="360" fill="{color}" opacity=".65"/>')
    svg.append(f'<text x="{x((start+end)/2)}" y="25" text-anchor="middle">{label}</text>')
for ns in range(30,171,10):
    svg.append(f'<path d="M{x(ns)} 38V360" stroke="#425473"/>')
    svg.append(f'<text x="{x(ns)}" y="388" text-anchor="middle">{ns}</text>')
svg.append('<text x="18" y="388">Time (ns)</text>')
for i,name in enumerate(names):
    y = 65 + i*40
    svg.append(f'<text x="18" y="{y}">{name.upper()}</text>')
    v = [b for t,b in traces[name] if t <= 30][-1]
    path = f'M120 {y-19*v}'
    for t,b in traces[name]:
        if t > 30:
            path += f'H{x(t)}V{y-19*b}'
    svg.append(f'<path d="{path}H1030" stroke="#60ebca" stroke-width="2" fill="none"/>')
Path('docs/write.svg').write_text('\n'.join(svg+['</g></svg>']))
