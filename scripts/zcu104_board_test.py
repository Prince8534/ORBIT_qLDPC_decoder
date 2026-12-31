#!/usr/bin/env python3
import argparse, mmap, os, struct, time

REG_CTRL, REG_STATUS, REG_CYCLE_COUNT, REG_WIN_COUNT = 0x00, 0x04, 0x08, 0x0C
REG_SYN_BASE, REG_LFSR_SEED = 0x10, 0x28

def run_on_pynq(base_addr: int, burn_sec: int):
    fd = os.open("/dev/mem", os.O_RDWR | os.O_SYNC)
    mem = mmap.mmap(fd, 0x1000, offset=base_addr)
    wr = lambda o, v: (mem.seek(o), mem.write(struct.pack("<I", v & 0xFFFFFFFF)))
    rd = lambda o: (mem.seek(o), struct.unpack("<I", mem.read(4))[0])[1]

    wr(REG_CTRL, 0x4); time.sleep(0.01)
    print(f"Detected ORBIT AXI-Lite core: LANES={(rd(REG_CYCLE_COUNT)>>16)&0xFFFF} @ 0x{base_addr:08X}")
    for i in range(5): wr(REG_SYN_BASE + 4*i, 0)
    wr(REG_CTRL, 0x1)
    while not (rd(REG_STATUS) & 0x2): pass
    st = rd(REG_STATUS)
    print(f"Zero-syn: conv={(st>>2)&1} iter={(st>>8)&0xFF} cyc={rd(REG_CYCLE_COUNT)&0xFFFF}")
    print("[POWER 1] IDLE for 3s (record VCCINT rail)..."); time.sleep(3.0)
    wr(REG_CTRL, 0x4); wr(REG_SYN_BASE, 0x00100081); wr(REG_LFSR_SEED, 0xACE12026)
    print(f"[POWER 2] BURN-IN for {burn_sec}s (record active VCCINT rail)...")
    wr(REG_CTRL, 0x8); t0 = time.time(); time.sleep(burn_sec); wr(REG_CTRL, 0x0); dt = time.time() - t0
    w = rd(REG_WIN_COUNT)
    print(f"Done: {w:,} windows in {dt:.2f}s ({w/dt:,.1f} windows/s)")
    mem.close(); os.close(fd)

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--addr", type=lambda x: int(x, 0), default=0xA0000000)
    ap.add_argument("--burn-sec", type=int, default=10)
    a = ap.parse_args(); run_on_pynq(a.addr, a.burn_sec)
