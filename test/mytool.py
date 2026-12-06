# A throwaway third-party CLI with no completion of its own.
while True:
    try:
        line = input("mytool> ")
    except EOFError:
        break
    print("mytool received: %r" % line, flush=True)
