#!/usr/bin/python3
"""Create a bounded, content-addressed ancestry proof; never writes Git objects."""
import base64,json,re,subprocess,sys
SHA=re.compile(r"[a-f0-9]{40}")
def git(*args):return subprocess.check_output(["git",*args])
def build(base,target):
 if not SHA.fullmatch(base) or not SHA.fullmatch(target) or base==target:raise ValueError("strict descendant SHAs required")
 nodes=[];cur=target;seen=set()
 for _ in range(128):
  if cur in seen:raise ValueError("cycle")
  seen.add(cur);raw=git("cat-file","commit",cur)
  if len(raw)>65536:raise ValueError("commit object too large")
  parents=[x[7:].decode("ascii") for x in raw.split(b"\n\n",1)[0].splitlines() if x.startswith(b"parent ")]
  selected=next((p for p in parents if p==base or subprocess.run(["git","merge-base","--is-ancestor",base,p],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL).returncode==0),None)
  if not selected:raise ValueError("not descendant of confirmed baseline")
  nodes.append({"oid":cur,"parent":selected,"object_b64":base64.b64encode(raw).decode("ascii")})
  if selected==base:
   value={"schema":1,"baseline":base,"target":target,"commits":nodes}
   if len(json.dumps(value).encode())>1024*1024:raise ValueError("proof size")
   return value
  cur=selected
 raise ValueError("proof exceeds 128 commits; operator review required")
if __name__=="__main__":
 if len(sys.argv)!=3:raise SystemExit("usage: build-ancestry-proof.py BASE TARGET")
 print(json.dumps(build(*sys.argv[1:]),sort_keys=True))
