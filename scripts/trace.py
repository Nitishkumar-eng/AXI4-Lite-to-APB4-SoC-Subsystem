"""Plot actual scalar and vector changes from tb.dut in the Icarus VCD."""
from pathlib import Path
from xml.sax.saxutils import escape

scope, ids, widths, waves = [], {}, {}, {}
t = 0
with Path('build/soc.vcd').open() as source:
    for line in source:
        line = line.strip()
        if line.startswith('$scope'):
            scope.append(line.split()[2])
        elif line.startswith('$upscope'):
            scope.pop()
        elif line.startswith('$var') and scope == ['tb', 'dut']:
            _, _, width, key, name, *_ = line.split()
            ids[key], widths[name], waves[name] = name, int(width), []
        elif line.startswith('#'):
            t = int(line[1:]) / 1000
        elif line and line[0] in '01xzb':
            value, key = line[1:].split() if line.startswith('b') else (line[0], line[1:])
            if key in ids:
                events = waves[ids[key]]
                if not events or events[-1][1] != value:
                    events.append((t, value))

def plot(file, title, start, end, names, highlights):
    rows = names.split()
    h = 133 + 37*len(rows)
    scale = 1050/(end-start)
    def x(time):
        return 163+(time-start)*scale
    svg = [f'<svg xmlns="http://www.w3.org/2000/svg" width="1240" height="{h}" viewBox="0 0 1240 {h}">',
           f'<title>{escape(title)}</title>',
           '<rect width="100%" height="100%" fill="#101c30"/>',
           '<g font-family="DejaVu Sans Mono,monospace" fill="#e2ebfa" font-size="15">',
           f'<text x="20" y="33" font-size="21" font-weight="bold">{escape(title)}</text>']
    for l,r,label,color in highlights:
        mid=(x(l)+x(r))/2
        svg.append(f'<rect x="{x(l)}" y="48" width="{x(r)-x(l)}" height="{h-89}" fill="{color}" opacity=".21"/>')
        svg.append(f'<text x="{mid}" y="68" fill="{color}" text-anchor="middle">{label}</text>')
    for n in range(start,end+1,10 if end-start<=180 else 20):
        svg.append(f'<path d="M{x(n)} 78V{h-40}" stroke="#30425a"/>')
        svg.append(f'<text x="{x(n)}" y="{h-14}" text-anchor="middle" fill="#acbdd7">{n}</text>')
    svg.append(f'<text x="20" y="{h-14}">Time (ns)</text>')
    for i,name in enumerate(rows):
        y=106+37*i
        svg.append(f'<text x="20" y="{y-4}">{name.upper()}</text>')
        events=waves[name]
        initial=[v for n,v in events if n<=start][-1]
        data=[(start,initial)]+[(n,v) for n,v in events if start<n<end]
        if widths[name]==1:
            path=f'M163 {y-19*int(initial)}'
            for n,v in data[1:]:
                path+=f'H{x(n):.2f}V{y-19*int(v)}'
            svg.append(f'<path d="{path}H1213" fill="none" stroke="#63e4ca" stroke-width="2"/>')
        else:
            for (n,v),(stop,_) in zip(data,data[1:]+[(end,None)]):
                a,b=x(n),x(stop)
                s='X' if 'x' in v else format(int(v,2),'X')
                if name in ('bresp','rresp'):
                    s={'0':'OKAY','2':'SLVERR','3':'DECERR'}.get(s,s)
                if name=='pstrb':
                    s=v.zfill(4)
                color='#ffad84' if s in ('SLVERR','DECERR') else '#91bfff'
                svg.append(f'<path d="M{a} {y-9}L{a+4} {y-21}H{b-4}L{b} {y-9}L{b-4} {y+3}H{a+4}Z" fill="#192e4b" stroke="{color}"><title>{s}</title></path>')
                if b-a>len(s)*9+7:
                    svg.append(f'<text x="{(a+b)/2}" y="{y-4}" text-anchor="middle">{s}</text>')
    Path(f'docs/{file}.svg').write_text('\n'.join(svg+['</g></svg>'])+'\n')

blue,orange,green='#8bc6ff','#ffb971','#69efce'
plot('write','01   RAM write  /  data before address',30,180,
     'clk wvalid wready awvalid awready psel penable pready paddr pwdata bvalid bready',
     [(40,50,'W',blue),(60,70,'AW',blue),(85,105,'Wait ×2',orange),(115,160,'Response held',green)])
plot('read','02   Byte enables  /  masked write and readback',190,410,
     'clk ram_sel pwrite penable pready pstrb pwdata prdata rvalid rready rdata',
     [(215,255,'Lanes 0 + 2',blue),(305,345,'Read',orange),(345,400,'11BB33DD',green)])
plot('gpio','03   GPIO  /  read completes while B is stalled',410,600,
     'clk awvalid arvalid gpio_sel penable pwrite gpio_out bvalid bready rvalid rready rdata',
     [(435,455,'OUT',blue),(465,485,'IN',green),(505,585,'B still pending',orange)])
plot('errors','04   Error responses  /  read-only and unmapped addresses',1260,1480,
     'clk psel penable timer_sel pslverr decode_error bvalid bresp rvalid rresp rdata',
     [(1285,1305,'RO',orange),(1355,1375,'Miss',blue),(1425,1445,'Miss',blue)])
plot('timer','05   One-shot timer  /  six clock cycles to interrupt',1560,1720,
     'clk timer_sel penable pwrite running count irq_en pending irq',
     [(1585,1605,'Start',blue),(1605,1665,'Countdown',orange),(1665,1720,'IRQ asserted',green)])
plot('reset','06   Reset  /  abort during wait and verify RAM retention',73440,73640,
     'clk resetn ram_sel penable pready pwrite bvalid rvalid rdata',
     [(73465,73480,'Abort',orange),(73480,73500,'Reset',blue),(73575,73615,'Readback',green)])
