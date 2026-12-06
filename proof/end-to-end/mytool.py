# A throwaway third-party CLI with no completion of its own. It logs every
# line it receives to ~/mytool.log, so a read-back can check what arrived.
import os, time
log = os.path.expanduser("~/mytool.log")
while True:
    try:
        line = input("mytool> ")
    except EOFError:
        break
    print("mytool received: %r" % line, flush=True)
    with open(log, "a") as f:
        f.write("%s\t%d\t%r\n" % (time.strftime("%H:%M:%S"), os.getpid(), line))
