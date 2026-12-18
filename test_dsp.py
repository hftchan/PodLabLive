"""Compile the render kernel and compare with an independent frequency response."""
import ctypes as c,math,subprocess,tempfile
from pathlib import Path
import numpy as np
root=Path(__file__).resolve().parent
with tempfile.TemporaryDirectory() as tmp:
    lib=Path(tmp)/'filter.so'
    subprocess.run(['cc','-std=c11','-Wall','-Wextra','-Werror','-O2','-shared','-fPIC',str(root/'Sources/App/PodEQ.c'),'-lm','-o',str(lib)],check=True)
    d=c.CDLL(str(lib))
d.pod_create.restype=c.c_void_p
p=c.POINTER(c.c_float)
d.pod_process.argtypes=[c.c_void_p,p,c.c_int]
d.pod_select.argtypes=[c.c_void_p,c.c_int]
d.pod_destroy.argtypes=[c.c_void_p]
n=65536
f=np.fft.rfftfreq(n,1/48000)[1:-1]
for number,name in enumerate(['Flat','Neutral-DF','Harman-2025','Neutral-Off']):
    obj=d.pod_create(number)
    samples=np.zeros((2,n),np.float32)
    samples[0,0]=1
    d.pod_process(obj,samples.ctypes.data_as(p),n)
    assert np.all(samples[1]==0)
    result=20*np.log10(abs(np.fft.rfft(samples[0].astype(float))[1:-1]))
    expected=np.full_like(f,-6.)
    if number:
        for line in (root/'Presets'/(name+'.txt')).read_text().splitlines()[1:]:
            words=line.split()
            fc,g,q=map(float,[words[5],words[8],words[11]])
            x=np.tan(np.pi*f/48000)/math.tan(math.pi*fc/48000)
            z=((x-1/x)*q)**2
            expected+=10*np.log10((z+10**(g/20))/(z+10**(-g/20)))
    error=max(abs(expected-result))
    print(name,'max error dB',round(error,7))
    assert error<.0001
    for i in range(20):
        d.pod_select(obj,i%4)
        samples[:,:]=.05
        d.pod_process(obj,samples.ctypes.data_as(p),n)
        assert np.isfinite(samples).all() and abs(samples).max()<.2
    d.pod_destroy(obj)
