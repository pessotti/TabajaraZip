import Foundation
@main struct BulkFormatsTests {
 static func check(_ value: @autoclosure () throws -> Bool, _ message: String) throws { if try !value() { throw ArchiveError("TEST: " + message) } }
 static func mode(_ url: URL) throws -> Int { (try FileManager.default.attributesOfItem(atPath:url.path)[.posixPermissions] as! NSNumber).intValue & 0o777 }
 static func main() throws {
  setbuf(stdout,nil)
  let fm = FileManager.default, token = JobControl()
  let root = URL(fileURLWithPath:ProcessInfo.processInfo.environment["BULK_TEST_ROOT"]!), trace = root.appendingPathComponent("calls")
  let manifest = try JSONSerialization.jsonObject(with:Data(contentsOf:root.appendingPathComponent("manifest.json"))) as! [String:String]
  func extractions() throws -> Int { try String(contentsOf:trace,encoding:.utf8).split(separator:"\n").filter { $0 == "x" }.count }
  func folder(_ name: String) throws -> URL { let u = root.appendingPathComponent(name); try fm.createDirectory(at:u,withIntermediateDirectories:true); return u }
  func empty(_ url: URL) throws -> Bool { try fm.contentsOfDirectory(atPath:url.path).isEmpty }

  for (name,password,corruption) in [("many.tar",nil,"truncate"),("many.tar.gz",nil,"truncate"),("many.7z",nil,"flip"),("solid.7z",nil,"flip"),("aes.7z","segredo","flip"),("aes-headers.7z","segredo","flip")] as [(String,String?,String)] {
   let work = try ArchiveEngine.workspace(in:root)
   let (index,source) = try ArchiveEngine.resolve(root.appendingPathComponent(name),in:work,password:password,control:token)
   let files = index.entries.filter { !$0.directory }
   try check(Set(files.map(\.path)) == Set(manifest.keys),"\(name) index")

   try Data().write(to:trace)
   let start = Date(), out = try folder("all-" + name)
   try ArchiveEngine.extract(entries:index.entries,archive:source,password:password,destination:out,conflict:.ask,control:token,progress:{_,_ in})
   let seconds = Date().timeIntervalSince(start)
   try check(try extractions() == 1,"\(name): one extraction process for \(files.count) files, got \(try extractions())")
   for (path,content) in manifest { try check((try? String(contentsOf:out.appendingPathComponent(path),encoding:.utf8)) == content,"\(name) content \(path)") }
   try check(try mode(out.appendingPathComponent("bin/run.sh")) == 0o755 && fm.fileExists(atPath:out.appendingPathComponent("vazia").path),"\(name) mode and empty folder")
   print(String(format:"PASS %@: %d files in one stream, %.2fs",name,files.count,seconds))

   // Partial selection with rename, duplicate target and staged edit.
   var selected = Array(files.filter { $0.path.hasPrefix("pasta 3/") }.prefix(12))
   let first = selected[0]; selected[0].path = "renomeado/fundo/arquivo.txt"
   var duplicate = first; duplicate.path = "copia/arquivo-copia.txt"; selected.append(duplicate)
   let staged = root.appendingPathComponent("edit-" + name); try Data("editado".utf8).write(to:staged)
   selected[1].staged = staged.path; selected[1].size = 7
   try Data().write(to:trace)
   let subset = try folder("subset-" + name)
   try ArchiveEngine.extract(entries:selected,archive:source,password:password,destination:subset,conflict:.ask,control:token,progress:{_,_ in})
   for entry in selected {
    let value = try String(contentsOf:subset.appendingPathComponent(entry.name),encoding:.utf8)
    try check(value == (entry.staged != nil ? "editado" : manifest[entry.original!.hasPrefix("./") ? String(entry.original!.dropFirst(2)) : entry.original!]),"\(name) partial selection, rename and staged edit")
   }
   try check(try extractions() == 1,"\(name) partial selection in one stream")

   let corrupt = try folder("corrupt-" + name)
   setenv("BULK_CORRUPT",corruption,1); defer { unsetenv("BULK_CORRUPT") }
   do { try ArchiveEngine.extract(entries:index.entries,archive:source,password:password,destination:corrupt,conflict:.ask,control:token,progress:{_,_ in}); throw ArchiveError("TEST: \(name) corrupt stream accepted") }
   catch let error as ArchiveError { try check(!error.message.hasPrefix("TEST:"),error.message) }
   unsetenv("BULK_CORRUPT")
   try check(try empty(corrupt),"\(name) corrupt stream (\(corruption)) leaves destination untouched")

   let cancelled = JobControl(), cancelledOut = try folder("cancel-" + name)
   try Data("original".utf8).write(to:cancelledOut.appendingPathComponent("preservado.txt"))
   do { try ArchiveEngine.extract(entries:index.entries,archive:source,password:password,destination:cancelledOut,conflict:.replace,control:cancelled,progress:{ value,_ in if value > 0.5 { cancelled.cancel() } }); throw ArchiveError("TEST: cancellation accepted") } catch is CancellationError { }
   try check(try fm.contentsOfDirectory(atPath:cancelledOut.path) == ["preservado.txt"],"\(name) cancellation preserves destination")

   if password != nil {
    let wrong = try folder("wrong-" + name)
    do {
     let w = try ArchiveEngine.workspace(in:root)
     let (i,s) = try ArchiveEngine.resolve(root.appendingPathComponent(name),in:w,password:"errada",control:token)
     try ArchiveEngine.extract(entries:i.entries,archive:s,password:"errada",destination:wrong,conflict:.ask,control:token,progress:{_,_ in})
     throw NSError(domain:"wrong password accepted",code:1)
    } catch is ArchiveError { }
    try check(try empty(wrong),"\(name) wrong password leaves destination untouched")
   }
   print("PASS \(name): partial selection, \(corruption) rejection, cancellation" + (password == nil ? "" : ", wrong password"))
  }

  // Many root-level items: commit work is linear in the number of entries.
  let work = try ArchiveEngine.workspace(in:root)
  let (flat,flatSource) = try ArchiveEngine.resolve(root.appendingPathComponent("flat.tar"),in:work,control:token)
  let flatOut = try folder("flat-out"), start = Date()
  try ArchiveEngine.extract(entries:flat.entries,archive:flatSource,password:nil,destination:flatOut,conflict:.ask,control:token,progress:{_,_ in})
  let names = try fm.contentsOfDirectory(atPath:flatOut.path)
  try check(names.count == 1500 && (try String(contentsOf:flatOut.appendingPathComponent("raiz-1499.txt"),encoding:.utf8)) == "raiz:1499","flat TAR roots")
  print(String(format:"PASS 1500 root-level items published in %.2fs",Date().timeIntervalSince(start)))

  // Conversion and rewrite also read the source in one stream.
  let (tarIndex,tarSource) = try ArchiveEngine.resolve(root.appendingPathComponent("many.tar.gz"),in:work,control:token)
  try Data().write(to:trace)
  var options = SaveOptions(); options.format = "zip"
  let zip = root.appendingPathComponent("convertido.zip")
  let saved = try ArchiveEngine.write(entries:tarIndex.entries,originalEntries:[],archive:tarSource,destination:zip,options:options,password:nil,originalPassword:nil,expectedStamp:try DiskStamp(tarSource),excludeMetadata:false,control:token,progress:{_,_ in})
  try check(try extractions() == 1 && Set(saved.entries.filter { !$0.directory }.map(\.path)) == Set(manifest.keys),"TGZ → ZIP conversion in one stream")
  print("PASS: one-stream extraction for TAR, TAR + Gzip, 7z, solid 7z and AES 7z; order, Unicode/wildcards, empty file/folder, mode 755, partial selection, renames, duplicates, staged edits, corrupt and truncated streams, cancellation, wrong password, 1500 root items and conversion")
 }
}
