# Appended to the verified local MPSSE driver by run.sh.
import sys, time
from pathlib import Path
import json

rate=int(sys.argv[1])
jtag=MPSSE()
try:
    jtag.initialize()
    jtag.frequency(1000000)
    jtag.check_id()

    def query(index):
        jtag.scan(False,64,index)
        v=jtag.scan(False,64,index)
        if v >> 48 != 0x494F or ((v >> 40) & 255) != index:
            raise RuntimeError(f"Unexpected ID/index: {v:016x}")
        return (v>>32)&255, v&0xffffffff

    candidates=[]
    for op in (0x286,0x287,0x288,0x289):
        jtag.check_id()
        jtag.scan(True,10,op)
        try:
            if all(query(0)[1]==rate for _ in range(3)):
                candidates.append(op)
        except RuntimeError:
            pass
    if len(candidates)!=1:
        raise RuntimeError(f"USER mapping: {candidates}")
    jtag.check_id(); jtag.scan(True,10,candidates[0])
    deadline=time.monotonic()+60
    while time.monotonic()<deadline:
        flags,value=query(0)
        if value!=rate: raise RuntimeError("Unexpected frequency ID")
        if flags==3: break
        time.sleep(0.1)
    else: raise RuntimeError("Timeout, PLL or benchmark not running")
    def stable(index):
        a=query(index); b=query(index)
        if a!=b or a[0]!=3: raise RuntimeError(f"Unstable result {index}: {a}, {b}")
        return a[1]
    if stable(10)!=0x00020008: raise RuntimeError("Expected protocol v2 / 8 delay lanes")
    bits=stable(1)
    errors_by_lag=[stable(2+i) for i in range(8)]
    if bits != 2**30 or any(e>bits for e in errors_by_lag):
        raise RuntimeError("Invalid bit/error count")
    for i,e in enumerate(errors_by_lag):
        print(f"LAG={i} BITS={bits} ERRORS={e} BER={e/bits:.9g}",flush=True)
    lag=min(range(8),key=errors_by_lag.__getitem__)
    errors=errors_by_lag[lag]
    result=dict(rate_MHz=rate,mode="SDR",bits=bits,errors=errors,BER=errors/bits,
                lag_bits=lag,errors_by_lag=errors_by_lag,
                raw_Mbps=rate,timing_review_required=True)
    Path(__file__).with_name("result.json").write_text(json.dumps(result,indent=2))
    print(f"RATE={rate} MHz  BEST_LAG={lag}  BITS={bits}  ERRORS={errors}  BER={errors/bits:.9g}",flush=True)
    print("IO_BENCH_PASS" if errors==0 else "IO_BENCH_ERRORS",flush=True)
    jtag.reset_tap()
except Exception as e:
    print("IO_BENCH_FAILED:",repr(e),flush=True)
    sys.exit(1)
finally:
    jtag.close()
