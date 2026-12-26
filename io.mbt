///|
/// Node.js filesystem boundary. Never emit an OS exception (it can contain
/// a private pathname). Stable snapshots use nanosecond timestamps.
#external
priv type Tree

///|
#external
priv type Entry

///|
#external
priv type Handle

///|
/// Open both roots as a unit. Do not compare a directory with itself or
/// one of its descendants, even through a path alias. Never follow links
/// encountered during traversal. A failed enumeration invalidates the run.
extern "js" fn enumerate(left : String, right : String) -> FixedArray[Tree] =
  #| (left, right) => {
  #|   const fs = process.getBuiltinModule("fs"), path = process.getBuiltinModule("path");
  #|   const stat = p => fs.lstatSync(p, {bigint:true});
  #|   const key = s => s.dev + ":" + s.ino;
  #|   const stamp = s => [key(s),s.size,s.mtimeNs,s.ctimeNs].join(":");
  #|   try {
  #|     if (!left || !right) return [];
  #|     const roots = [left, right].map(p => fs.realpathSync.native(p));
  #|     for (const [a,b] of [roots, [roots[1],roots[0]]]) {
  #|       const rel = path.relative(a,b);
  #|       if (!path.isAbsolute(rel) && rel !== ".." && !rel.startsWith(".."+path.sep)) return [];
  #|     }
  #|     const seen = new Set();
  #|     return roots.map(root => {
  #|       const tree = {files:[], directories:[], ignored:0, links:0};
  #|       const stack = [root];
  #|       while (stack.length) {
  #|         const dir = stack.pop(), info = stat(dir);
  #|         if (!info.isDirectory() || seen.has(key(info))) throw Error();
  #|         seen.add(key(info));
  #|         tree.directories.push({path:dir, stamp:stamp(info)});
  #|         for (const name of fs.readdirSync(dir)) {
  #|           if (name.includes("\uFFFD")) throw Error();
  #|           const p = path.join(dir, name), s = stat(p);
  #|           if (s.isSymbolicLink()) { tree.links++; continue; }
  #|           if (s.isDirectory()) { stack.push(p); continue; }
  #|           if (!s.isFile() || !/\.(jpe?g|heic|mov)$/i.test(name)) {
  #|             tree.ignored++;
  #|             continue;
  #|           }
  #|           const label = path.relative(root,p).split(path.sep).join("/");
  #|           const signature = stamp(s);
  #|           tree.files.push({path:p, label, key:key(s), stamp:signature,
  #|             size:s.size > 2147483647n ? -1 : Number(s.size), matches:t => stamp(t) === signature});
  #|         }
  #|       }
  #|       tree.files.sort((a,b) => a.label < b.label ? -1 : a.label > b.label ? 1 : 0);
  #|       tree.stable = () => {
  #|         try {
  #|           const same = e => stamp(stat(e.path)) === e.stamp;
  #|           return tree.files.every(same) && tree.directories.every(same);
  #|         } catch { return false; }
  #|       };
  #|       return tree;
  #|     });
  #|   } catch { return []; }
  #| }

///|
extern "js" fn Tree::entries(self : Tree) -> FixedArray[Entry] =
  #| t => t.files

///|
extern "js" fn Tree::ignored(self : Tree) -> Int32 =
  #| t => t.ignored

///|
extern "js" fn Tree::links(self : Tree) -> Int32 =
  #| t => t.links

///|
extern "js" fn Tree::stable(self : Tree) -> Bool =
  #| t => t.stable()

///|
extern "js" fn Entry::name(self : Entry) -> String =
  #| e => e.label

///|
extern "js" fn Entry::size(self : Entry) -> Int32 =
  #| e => e.size

///|
extern "js" fn Entry::shares_file(self : Entry, other : Entry) -> Bool =
  #| (a,b) => a.key === b.key

///|
/// Fail closed if the file changed between directory listing and opening.
extern "js" fn Entry::open_read(self : Entry) -> Handle =
  #| e => {
  #|   const fs = process.getBuiltinModule("fs");
  #|   let fd;
  #|   try {
  #|     fd = fs.openSync(e.path, fs.constants.O_RDONLY | fs.constants.O_NOFOLLOW | fs.constants.O_NONBLOCK);
  #|     const current = () => e.matches(fs.fstatSync(fd, {bigint:true}));
  #|     if (!current()) throw Error();
  #|     return {fd, current, start:0, cache:new Uint8Array(0), size:e.size};
  #|   } catch {
  #|     if (fd !== undefined) { try { fs.closeSync(fd); } catch {} }
  #|     return null;
  #|   }
  #| }

///|
/// A small read-ahead window amortizes the metadata parser's field reads.
/// Metadata views can outlive a refill, so their storage is immutable.
/// During comparison each handle owns a separate window. The verifier
/// consumes both views before either handle advances to the next block.
extern "js" fn Handle::read(
  self : Handle,
  at : Int32,
  len : Int32,
  comparing : Bool,
) -> Bytes =
  #| (handle, at, len, comparing) => {
  #|   try {
  #|     const fs = process.getBuiltinModule("fs");
  #|     if (!handle || at < 0 || len < 0 || at > handle.size - len) return new Uint8Array(0);
  #|     if (at < handle.start || at + len > handle.start + handle.cache.length) {
  #|       const start = !comparing && at + len <= 16384 ? 0 : at;
  #|       const size = comparing ? len : Math.min(handle.size-start, Math.max(len,16384));
  #|       const block = comparing && handle.cache.length === size ? handle.cache : new Uint8Array(size);
  #|       for (let done = 0; done < size;) {
  #|         const n = fs.readSync(handle.fd,block,done,size-done,start+done);
  #|         if (!n) return new Uint8Array(0);
  #|         done += n;
  #|       }
  #|       handle.start = start;
  #|       handle.cache = block;
  #|     }
  #|     return handle.cache.subarray(at-handle.start,at-handle.start+len);
  #|   } catch { return new Uint8Array(0); }
  #| }

///|
extern "js" fn Handle::close(self : Handle) -> Bool =
  #| h => {
  #|   if (!h) return false;
  #|   let ok = false;
  #|   try { ok = h.current(); } catch {}
  #|   try { process.getBuiltinModule("fs").closeSync(h.fd); } catch { return false; }
  #|   return ok;
  #| }

///|
/// Exit naturally so a large JSON report can drain to a pipe.
extern "js" fn finish(code : Int32) -> Unit =
  #| code => { process.exitCode = code; }

///|
extern "js" fn diagnostic(message : String) -> Unit =
  #| message => console.error(message)
