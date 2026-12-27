import sys, json, subprocess as sp
o=sys.argv[1]; F,X=sys.argv[2:4]
r=json.load(open(o+'/roteiro.json',encoding='utf-8')); c=r['cenas']; P=r['passagem']; at=[]; t=0
for k in c: at.append(t); t+=k['fim']-P
T=t+P; inp=[]; f=[]
for i,k in enumerate(c):
    inp+=['-i',f"{o}/cenas/{k['arquivo']}.mp4"]
    f.append(f"[{i}:v]trim=0:{k['fim']},setpts=PTS-STARTPTS,fps=24,settb=1/24,format=yuv420p[v{i}]"); f.append(f"[{i}:a]atrim=0:{k['fim']},asetpts=PTS-STARTPTS,volume={k['som']}[a{i}]")
v,a='v0','a0'
for i in range(1,len(c)):
    f.append(f"[{v}][v{i}]xfade=transition=fade:duration={P}:offset={at[i]:.3f}[x{i}]"); f.append(f"[{a}][a{i}]acrossfade=d={P}:c1=tri:c2=tri[y{i}]"); v,a=f'x{i}',f'y{i}'
n=len(c); inp+=['-i',o+'/trilha.wav']
f.append(f"[{v}]fade=t=in:st=0:d=0.8[limpo]")
f.append(f"[{a}]afade=t=in:st=0:d=1[amb];[amb][{n}:a]amix=inputs=2:normalize=0:duration=longest,alimiter=limit=0.89,loudnorm=I=-17:TP=-1.5:LRA=11,aresample=48000[som]")
def run(cmd):
    p=sp.run(cmd,capture_output=True,text=True)
    if p.returncode: print(p.stderr[-1500:]); sys.exit(1)
run([F,'-y',*inp,'-filter_complex',';'.join(f),'-map','[limpo]','-map','[som]','-t',f'{T:.3f}','-c:v','ffv1','-c:a','pcm_s16le',o+'/limpo.mkv'])
g=['[0:v]scale=1080:1920:flags=lanczos[b]']; b='b'; inp=['-i',o+'/limpo.mkv']
for k,x in enumerate(r['textos']):
    s,e=at[x['cena']]+x['de'],at[x['cena']]+x['ate']; inp+=['-loop','1','-t',f'{T:.2f}','-i',f'{o}/texto/t{k}.png']
    g.append(f"[{k+1}:v]format=rgba,fade=t=in:st={s:.2f}:d=0.7:alpha=1,fade=t=out:st={e-.6:.2f}:d=0.6:alpha=1[t{k}]"); g.append(f"[{b}][t{k}]overlay=enable='between(t,{s:.2f},{e:.2f})'[b{k}]"); b=f'b{k}'
run([F,'-y',*inp,'-filter_complex',';'.join(g),'-map',f'[{b}]','-map','0:a','-r','24','-t',f'{T:.3f}','-c:v','ffv1','-c:a','pcm_s16le',o+'/textos.mkv'])
run([X,'-y','-i',o+'/textos.mkv','-c:v','libx264','-preset','slow','-crf','20','-pix_fmt','yuv420p','-c:a','aac','-b:a','192k','-movflags','+faststart',o+'/abertura-com-passagens.mp4'])
print('%.2f s'%T)
