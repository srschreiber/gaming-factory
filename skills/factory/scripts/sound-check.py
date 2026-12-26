# An ear made of numbers: what small speakers play of a sound, and whether it rings like a tuning fork.
import aud,sys,os,re,numpy as np
src,ans=sys.argv[sys.argv.index('--')+1:][:2]
def load(p):
    s=aud.Sound.file(p); r=s.specs[0]; a=s.data().astype(float).reshape(-1,s.specs[1]).mean(1); return a,r
def ear(a,r):
    n=len(a); F=np.fft.rfft(a,2*n); f=np.fft.rfftfreq(2*n,1/r)
    hp=1/np.sqrt(1+(350/np.maximum(f,1))**6)              # a laptop or phone speaker
    b=np.fft.irfft(F*hp)[:n]
    w=int(r*.05)
    def loud(x):
        e=np.convolve(x**2,np.ones(w)/w,'valid') if n>w else np.array([(x**2).sum()/w]); return 10*np.log10(e.max()+1e-12)
    env=np.convolve(b**2,np.ones(w)/w,'same'); heard=(env>env.max()*.01).sum()/r
    k=int(np.argmax(env)); t=a[k+int(.06*r):k+int(.5*r)]; ring=0
    if len(t)>r*.08 and (t**2).mean()>1e-7:
        P=np.abs(np.fft.rfft(t*np.hanning(len(t))))**2; g=np.fft.rfftfreq(len(t),1/r); P=P[g>60]; P.sort(); ring=P[-5:].sum()/P.sum()
    return loud(a),loud(b),heard,ring
if __name__=='__main__':
    at={}
    for r_,_,fs in os.walk(src):
        for f in fs:
            if os.path.splitext(f)[1] in('.wav','.ogg') and not any(x in r_ for x in('alkakrab','pirate','nefera','seas')): at[os.path.splitext(f)[0]]=os.path.join(r_,f)
    for l in open(ans):
        v,name,fs=l.rstrip('\n').split('|')
        x=np.array([ear(*load(at[f])) for f in fs.split()])
        m=x.mean(0); print("EAR|%-5s|%-26s|full=%.0f|small=%.0f|lost=%.0f|heard=%.2fs|ring=%.2f"%(v,name,m[0],m[1],m[0]-m[1],m[2],x[:,3].max()))
