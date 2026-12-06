# A throwaway third-party CLI with no completion of its own. With MYTOOL_LOG
# set, it also writes each line it receives to that file, for read-back.
import os
log = os.environ.get("MYTOOL_LOG")
while True:
    try:
        line = input("mytool> ")
    except EOFError:
        break
    print("mytool received: %r" % line, flush=True)
    if log:
        with open(log, "a") as f:
            f.write(line + "\n")
