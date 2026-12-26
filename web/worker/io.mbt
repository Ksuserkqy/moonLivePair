///|
/// Browser File handles never leave this worker during a scan. Keep only a
/// small per-reader window and release the reader once its operation ends.
#external
priv type Input

///|
#external
priv type Reader

///|
extern "js" fn Input::label(self : Input) -> String =
  #| item => item.label

///|
extern "js" fn Input::size(self : Input) -> Int32 =
  #| item => item.file.size > 2147483647 ? -1 : item.file.size

///|
extern "js" fn Input::reader(self : Input) -> Reader =
  #| item => ({file:item.file, io:new FileReaderSync(), start:0, cache:new Uint8Array(0)})

///|
extern "js" fn Reader::read(self : Reader, at : Int32, len : Int32) -> Bytes =
  #| (r,at,len) => {
  #|   try {
  #|     if (at < r.start || at + len > r.start + r.cache.length) {
  #|       const start = at + len <= 16384 ? 0 : at;
  #|       const slice = r.file.slice(start, start + Math.max(len,16384));
  #|       r.cache = new Uint8Array(r.io.readAsArrayBuffer(slice));
  #|       r.start = start;
  #|     }
  #|     return r.cache.subarray(at-r.start,at-r.start+len);
  #|   } catch { return new Uint8Array(0); }
  #| }

///|
extern "js" fn progress(done : Int32, total : Int32) -> Unit =
  #| (done,total) => self.postMessage({type:"progress",done,total})

///|
extern "js" fn clock_ms() -> Double =
  #| () => performance.now()

///|
/// Do not forward paths or identifiers, even when a named report was requested.
extern "js" fn comparing(
  source : Int32,
  copy : Int32,
  matched : Int32,
  size : Int32,
) -> Unit =
  #| (source,copy,matched,size) => self.postMessage({type:"comparing",source,copy,matched,size})

///|
extern "js" fn listen(
  scan : (FixedArray[Input], FixedArray[Input], Bool) -> String,
  simulate : (FixedArray[String]) -> String,
  checklist : (Int32) -> String,
) -> Unit =
  #| (scan,simulate,checklist) => {
  #|   self.onmessage = ({data}) => {
  #|     try {
  #|       if (data.type === "scan") {
  #|         const audit = JSON.parse(scan(data.original,data.backup,data.names));
  #|         self.postMessage({type:"report",audit});
  #|       } else if (data.type === "preview") {
  #|         const preview = JSON.parse(simulate(data.tokens));
  #|         self.postMessage({type:"preview",preview,serial:data.serial});
  #|       } else if (data.type === "checklist") {
  #|         self.postMessage({type:"checklist",text:checklist(data.skipped)});
  #|       }
  #|     } catch { self.postMessage({type:"error"}); }
  #|   };
  #| }
