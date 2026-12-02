import Foundation
import AppKit
@main struct OpeningExtractionTests {
 @MainActor static func wait(_ doc:ArchiveDocument) async throws {
  for _ in 0..<600 { if !doc.busy { break }; try await Task.sleep(nanoseconds:50_000_000) }
  if let error=doc.error { throw ArchiveError(error) };precondition(!doc.busy)
 }
 @MainActor static func main() async throws {
  let fm=FileManager.default,root=try ArchiveEngine.workspace();defer{ArchiveEngine.removeTemporary(root)}
  let source=root.appendingPathComponent("source"),stage=try ArchiveEngine.workspace(in:root)
  try fm.createDirectory(at:source.appendingPathComponent("single"),withIntermediateDirectories:true)
  try Data("content".utf8).write(to:source.appendingPathComponent("single/file.txt"))
  let entries=try ArchiveEngine.scan([source.appendingPathComponent("single")],prefix:"",staging:stage,control:JobControl())
  for variant in ["direct","single","multiple","encrypted"] {
   let parent=root.appendingPathComponent(variant);try fm.createDirectory(at:parent,withIntermediateDirectories:true)
   let archive=parent.appendingPathComponent("archive.zip")
   var input=entries,opts=SaveOptions();if variant=="multiple" { var file=entries.first{!$0.directory}!;file.path="other.txt";input.append(file) }
   if variant=="encrypted"{opts.encrypt=true}
   _=try ArchiveEngine.write(entries:input,originalEntries:[],archive:nil,destination:archive,options:opts,password:opts.encrypt ? "secret":nil,originalPassword:nil,expectedStamp:nil,excludeMetadata:false,control:JobControl(),progress:{_,_ in})
   let index=try ArchiveEngine.list(archive)
   let expected=variant=="multiple" ? parent.appendingPathComponent("archive") : parent
   precondition(ArchiveEngine.openingExtractionDestination(archive,entries:index.entries,asFolder:variant != "direct").path==expected.path)
   let doc=ArchiveDocument(storage:root.appendingPathComponent("support-"+variant));doc.conflict = .replace
   var success=false
   doc.extractOnOpening(archive,asFolder:variant != "direct",password:opts.encrypt ? "secret":nil){success=$0}
   try await wait(doc)
   precondition(success && !doc.opened && doc.entries.isEmpty)
   let content=try String(contentsOf:expected.appendingPathComponent("single/file.txt"),encoding:.utf8);precondition(content=="content")
   if variant=="multiple"{precondition(fm.fileExists(atPath:expected.appendingPathComponent("other.txt").path))}
   print("PASS opening extraction:",variant)
  }
  let archive=root.appendingPathComponent("cancel.zip")
  _=try ArchiveEngine.write(entries:entries,originalEntries:[],archive:nil,destination:archive,options:SaveOptions(),password:nil,originalPassword:nil,expectedStamp:nil,control:JobControl(),progress:{_,_ in})
  let doc=ArchiveDocument(storage:root.appendingPathComponent("cancel-support"));var success=true
  doc.extractOnOpening(archive,asFolder:false){success=$0};doc.cancelOperation()
  for _ in 0..<600 {if !doc.busy{break};try await Task.sleep(nanoseconds:50_000_000)}
  precondition(!success && fm.fileExists(atPath:archive.path))
  print("PASS cancellation preserves ZIP and does not signal success")
 }
}
