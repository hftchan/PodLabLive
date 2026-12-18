"""Native kernel validation. Requires NumPy and cc."""
import ctypes as c, subprocess, tempfile
from pathlib import Path
import numpy as np
root=Path(__file__).resolve().parent
with tempfile.TemporaryDirectory() as tmp:
    lib=Path(tmp)/'filter.so'
    subprocess.run(['cc','-std=c11','-Wall','-Wextra','-Werror','-O2','-shared','-fPIC',str(root/'Sources/App/PodEQ.c'),'-lm','-o',str(lib)],check=True)
    d=c.CDLL(str(lib))
d.pod_create.restype=c.c_void_p
fp=c.POINTER(c.c_float)
dp=c.POINTER(c.c_double)
d.pod_process.argtypes=[c.c_void_p,fp,c.c_int]
d.pod_set.argtypes=[c.c_void_p,dp,c.c_double,c.c_double,c.c_int]
d.pod_curve.argtypes=[dp,dp,c.c_int]
d.pod_curve.restype=c.c_double
d.pod_peak.argtypes=[c.c_void_p,c.c_int]
d.pod_peak.restype=c.c_float
d.pod_destroy.argtypes=[c.c_void_p]
n=65536
f=np.fft.rfftfreq(n,1/48000)[1:-1]
def process(samples):
    d.pod_process(obj,samples.ctypes.data_as(fp),samples.shape[1])
def config(filters,gain=-6,pan=0,bypass=0):
    assert filters.shape==(10,4)
    d.pod_set(obj,filters.ctypes.data_as(dp),gain,pan,bypass)
def impulse():
    process(np.zeros((2,1024),np.float32))
    samples=np.zeros((2,n),np.float32)
    samples[0,0]=1
    process(samples)
    assert np.all(samples[1]==0)
    return 20*np.log10(abs(np.fft.rfft(samples[0].astype(float))[1:-1]))
obj=d.pod_create()
for name in ['Neutral-DF','Harman-2025','Neutral-Off']:
    expected=np.full_like(f,-6.)
    filters=[]
    for line in (root/'Presets'/(name+'.txt')).read_text().splitlines()[1:]:
        words=line.split()
        fc,g,q=map(float,[words[5],words[8],words[11]])
        filters.append([fc,g,q,0])
        x=np.tan(np.pi*f/48000)/np.tan(np.pi*fc/48000)
        z=((x-1/x)*q)**2
        expected+=10*np.log10((z+10**(g/20))/(z+10**(-g/20)))
    v=np.array(filters)
    config(v)
    result=impulse()
    error=max(abs(expected-result))
    print(name,'max error dB',round(error,7))
    assert error<.0001
    limit=d.pod_curve(v.ctypes.data_as(dp),None,0)
    assert max(expected)+6+limit<=-.98
    config(v,bypass=1)
    assert max(abs(impulse()+6))<.0001
for mode in [1,2]:
    v[:,1]=0
    v[0]=[1000,6,.707,mode]
    config(v,gain=-9)
    db=impulse()
    a,b=(-3,-9) if mode==1 else (-9,-3)
    assert abs(db[0]-a)<.01 and abs(db[-1]-b)<.01
config(v,pan=1)
process(np.zeros((2,1024),np.float32))
test=np.full((2,2048),0.1,np.float32)
process(test)
assert np.all(test[0]==0) and np.any(test[1]!=0)
assert d.pod_peak(obj,1)>0 and d.pod_peak(obj,1)==0
rng=np.random.default_rng(42)
for i in range(300):
    v[:,0]=rng.uniform(20,20000,10)
    v[:,1]=rng.uniform(-12,12,10)
    v[:,2]=rng.uniform(.2,10,10)
    v[:,3]=rng.integers(0,3,10)
    config(v)
    test=rng.normal(size=(2,512)).astype(np.float32)
    process(test)
    assert np.isfinite(test).all() and np.max(abs(test))<=1
d.pod_destroy(obj)
print('Headroom, bypass, shelves, stereo separation, pan, peak reset and 300 switches passed')
