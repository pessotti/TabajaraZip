import Foundation
@main struct TarGzTests {
 static func check(_ value: @autoclosure () throws -> Bool, _ message: String) throws { if try !value() { throw ArchiveError("TEST: " + message) } }
 static func rejects(_ label: String, _ body: () throws -> Void) throws {
  do { try body() } catch { return }
  throw ArchiveError("TEST: accepted " + label)
 }
 static func mode(_ url: URL) throws -> Int { (try FileManager.default.attributesOfItem(atPath:url.path)[.posixPermissions] as! NSNumber).intValue & 0o777 }
 static func main() throws {
  setbuf(stdout,nil)
  let fm = FileManager.default, token = JobControl()
  let root = URL(fileURLWithPath:ProcessInfo.processInfo.environment["TARGZ_TEST_ROOT"]!)
  let manifest = try JSONSerialization.jsonObject(with:Data(contentsOf:root.appendingPathComponent("manifest.json"))) as! [String:String]
  func url(_ name: String) -> URL { URL(fileURLWithPath:"/tmp/" + name) }

  // Names: compound suffix is one extension; .tgz and .tar.gz map to the same write format.
  try check(ArchiveEngine.archiveExtension(url("Backup.TAR.GZ")) == "tar.gz" && ArchiveEngine.archiveExtension(url("a.tgz")) == "tgz" && ArchiveEngine.archiveExtension(url("a.gz")) == "gz","archive extension")
  try check(ArchiveEngine.writeFormat(for:url("a.tar.gz")) == "tgz" && ArchiveEngine.writeFormat(for:url("a.tgz")) == "tgz" && ArchiveEngine.writeFormat(for:url("a.gz")) == nil && ArchiveEngine.writeFormat(for:url("a.zip")) == "zip","write format by name")
  try check(ArchiveEngine.archiveStem(url("dados.v2.tar.gz")) == "dados.v2" && ArchiveEngine.archiveStem(url("dados.tgz")) == "dados" && ArchiveEngine.archiveStem(url("tar.gz")) == "tar" && ArchiveEngine.archiveStem(url("sem extensão")) == "sem extensão","stem")
  let names = root.appendingPathComponent("names"); try fm.createDirectory(at:names,withIntermediateDirectories:true)
  for name in ["copia.tar.gz","nota.txt","LEIA"] { try Data().write(to:names.appendingPathComponent(name)) }
  try check(ArchiveEngine.unique(names.appendingPathComponent("copia.tar.gz")).lastPathComponent == "copia (2).tar.gz","keep both keeps .tar.gz together")
  try check(ArchiveEngine.unique(names.appendingPathComponent("nota.txt")).lastPathComponent == "nota (2).txt" && ArchiveEngine.unique(names.appendingPathComponent("LEIA")).lastPathComponent == "LEIA (2)","keep both for simple names unchanged")
  let flat = [ArchiveEntry(path:"a.txt",directory:false,size:1),ArchiveEntry(path:"b.txt",directory:false,size:1)]
  try check(ArchiveEngine.openingExtractionDestination(root.appendingPathComponent("fotos.tar.gz"),entries:flat,asFolder:true).lastPathComponent == "fotos","opening destination folder without .tar")
  print("PASS names: .tar.gz/.tgz format, stem, keep both and extraction folder")

  for name in ["python.tar.gz","system.tgz","python.tgz"] {
   let archive = root.appendingPathComponent(name)
   let work = try ArchiveEngine.workspace(in:root)
   let (index,source) = try ArchiveEngine.resolve(archive,in:work,control:token)
   try check(index.format == "tgz" && source != archive && source.pathExtension == "tar","\(name) resolves to inner TAR")
   let files = Dictionary(uniqueKeysWithValues:index.entries.filter { !$0.directory }.map { ($0.path,$0) })
   try check(Set(files.keys) == Set(manifest.keys),"\(name) lists every member: \(files.keys.sorted().prefix(3))")
   try check(index.entries.contains { $0.path == "projeto/vazia" && $0.directory },"\(name) keeps empty folder")
   let out = root.appendingPathComponent("out-" + name); try fm.createDirectory(at:out,withIntermediateDirectories:true)
   try ArchiveEngine.extract(entries:index.entries,archive:source,password:nil,destination:out,conflict:.ask,control:token,progress:{_,_ in})
   for (path,content) in manifest { try check((try? String(contentsOf:out.appendingPathComponent(path),encoding:.utf8)) == content,"\(name) content \(path)") }
   try check(try mode(out.appendingPathComponent("projeto/bin/run.sh")) == 0o755,"\(name) keeps executable bit")
   try check(fm.fileExists(atPath:out.appendingPathComponent("projeto/vazia").path),"\(name) extracts empty folder")
   let part = root.appendingPathComponent("part-" + name); try fm.createDirectory(at:part,withIntermediateDirectories:true)
   try ArchiveEngine.extract(entries:ArchiveEngine.selectedEntries(index.entries,paths:["projeto/pasta 1"]),archive:source,password:nil,destination:part,conflict:.ask,control:token,progress:{_,_ in})
   let partial = try fm.contentsOfDirectory(atPath:part.appendingPathComponent("pasta 1").path)
   try check(partial.count == manifest.keys.filter { $0.hasPrefix("projeto/pasta 1/") }.count && (try fm.contentsOfDirectory(atPath:part.path)) == ["pasta 1"],"\(name) partial extraction")
   print("PASS open/extract: " + name)
  }

  try rejects("truncated .tar.gz") { let w = try ArchiveEngine.workspace(in:root); _ = try ArchiveEngine.resolve(root.appendingPathComponent("truncated.tar.gz"),in:w,control:token) }
  print("PASS reject: truncated .tar.gz")
  do {
   let w = try ArchiveEngine.workspace(in:root)
   let (index,source) = try ArchiveEngine.resolve(root.appendingPathComponent("not-tar.tgz"),in:w,control:token)
   try check(index.format == "gzip" && index.entries.count == 1 && source.lastPathComponent == "not-tar.tgz" && (try fm.contentsOfDirectory(atPath:w.path)).isEmpty,".tgz without TAR stays a gzip member")
   print("PASS .tgz without TAR opens as gzip member")
  }

  // Create .tar.gz from files and read it back with the system tar.
  let stage = try ArchiveEngine.workspace(in:root)
  let scanned = try ArchiveEngine.scan([root.appendingPathComponent("src/projeto")],prefix:"",staging:stage,control:token)
  var options = SaveOptions(); options.format = ArchiveEngine.writeFormat(for:root.appendingPathComponent("novo.tar.gz"))!
  let created = root.appendingPathComponent("novo.tar.gz")
  let saved = try ArchiveEngine.write(entries:scanned,originalEntries:[],archive:nil,destination:created,options:options,password:nil,originalPassword:nil,expectedStamp:nil,excludeMetadata:false,control:token,progress:{_,_ in})
  try check(Set(saved.entries.filter { !$0.directory }.map(\.path)) == Set(manifest.keys),"created .tar.gz verified")
  let magic = try FileHandle(forReadingFrom:created).read(upToCount:2)
  try check(magic == Data([0x1f,0x8b]),"created file is gzip")
  let systemOut = root.appendingPathComponent("system-out"); try fm.createDirectory(at:systemOut,withIntermediateDirectories:true)
  let tar = Process(); tar.executableURL = URL(fileURLWithPath:"/usr/bin/tar"); tar.arguments = ["-xzf",created.path,"-C",systemOut.path]
  try tar.run(); tar.waitUntilExit(); try check(tar.terminationStatus == 0,"system tar reads created .tar.gz")
  for (path,content) in manifest { try check((try? String(contentsOf:systemOut.appendingPathComponent(path),encoding:.utf8)) == content,"system tar content \(path)") }
  try check(try mode(systemOut.appendingPathComponent("projeto/bin/run.sh")) == 0o755,"created .tar.gz keeps executable bit")
  print("PASS create .tar.gz readable by system tar")

  // Edit and save in place, as the document does: source is the resolved TAR, destination the .tar.gz.
  let work = try ArchiveEngine.workspace(in:root)
  let (opened,content) = try ArchiveEngine.resolve(created,in:work,control:token)
  let removed = "projeto/pasta 0/ação[0]*.txt", renamedFrom = "projeto/pasta 1/ação[1]*.txt"
  var edited = opened.entries.filter { $0.path != removed }.map { entry -> ArchiveEntry in var entry = entry; if entry.path == renamedFrom { entry.path = "projeto/renomeado.txt" }; return entry }
  let added = root.appendingPathComponent("novo.txt"); try Data("adicionado".utf8).write(to:added)
  edited.append(ArchiveEntry(path:"projeto/novo.txt",directory:false,size:10,staged:added.path))
  let before = try Data(contentsOf:created)
  let cancelled = JobControl(); cancelled.cancel()
  try rejects("cancelled save") { _ = try ArchiveEngine.write(entries:edited,originalEntries:opened.entries,archive:content,destination:created,options:options,password:nil,originalPassword:nil,expectedStamp:try DiskStamp(content),excludeMetadata:false,control:cancelled,progress:{_,_ in}) }
  try check(try Data(contentsOf:created) == before,"cancelled save preserves .tar.gz")
  _ = try ArchiveEngine.write(entries:edited,originalEntries:opened.entries,archive:content,destination:created,options:options,password:nil,originalPassword:nil,expectedStamp:try DiskStamp(content),excludeMetadata:false,control:token,progress:{_,_ in})
  let (reopened,resolved) = try ArchiveEngine.resolve(created,in:work,control:token)
  let paths = Set(reopened.entries.map(\.path))
  try check(reopened.format == "tgz" && !paths.contains(removed) && !paths.contains(renamedFrom) && paths.contains("projeto/renomeado.txt") && paths.contains("projeto/novo.txt"),"in-place save of .tar.gz")
  let probe = root.appendingPathComponent("probe.txt")
  try ArchiveEngine.materialize(reopened.entries.first { $0.path == "projeto/renomeado.txt" }!,archive:resolved,password:nil,to:probe,control:token)
  try check(try String(contentsOf:probe,encoding:.utf8) == manifest[renamedFrom],"renamed content kept")
  print("PASS edit and save .tar.gz in place, cancellation preserves original")

  // Conversion both ways.
  var zip = SaveOptions(); zip.format = "zip"
  let converted = root.appendingPathComponent("convertido.zip")
  _ = try ArchiveEngine.write(entries:reopened.entries,originalEntries:[],archive:resolved,destination:converted,options:zip,password:nil,originalPassword:nil,expectedStamp:try DiskStamp(resolved),excludeMetadata:false,control:token,progress:{_,_ in})
  let zipIndex = try ArchiveEngine.list(converted)
  let back = root.appendingPathComponent("de-volta.tgz")
  let backIndex = try ArchiveEngine.write(entries:zipIndex.entries,originalEntries:[],archive:converted,destination:back,options:options,password:nil,originalPassword:nil,expectedStamp:try DiskStamp(converted),excludeMetadata:false,control:token,progress:{_,_ in})
  try check(Set(backIndex.entries.filter { !$0.directory }.map(\.path)) == Set(reopened.entries.filter { !$0.directory }.map(\.path)),"tgz → zip → tgz")
  print("PASS conversion .tar.gz → ZIP → .tgz")

  let large = root.appendingPathComponent("large.tar.gz")
  if fm.fileExists(atPath:large.path) {
   let w = try ArchiveEngine.workspace(in:root)
   let (index,source) = try ArchiveEngine.resolve(large,in:w,control:token)
   try check(index.format == "tgz" && index.entries.contains { $0.path == "grande/zeros.bin" && $0.size == (4 << 30) + 12345 },"TAR over 4 GiB inside gzip")
   ArchiveEngine.removeTemporary(source)
   print("PASS .tar.gz with TAR over 4 GiB (gzip ISIZE wraps)")
  } else { print("SKIP .tar.gz over 4 GiB (set TABAJARA_LARGE_TGZ_TEST=1)") }
  print("PASS: TAR + Gzip open, list, extract, partial extraction, create, system tar interoperability, in-place save, cancellation, conversion and names")
 }
}
