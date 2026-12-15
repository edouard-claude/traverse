import Foundation

struct Territories {
  let folder: URL
  var active: URL { folder.appendingPathComponent("active.traverse") }
  func stage(_ url: URL) throws -> (URL, Graph) {
    let fm = FileManager.default
    try fm.createDirectory(at: folder, withIntermediateDirectories: true)
    let tmp = folder.appendingPathComponent(UUID().uuidString + ".tmp")
    let info = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
    guard info.isRegularFile == true, let size = info.fileSize, size > 0, size < 300_000_000 else {
      throw Problem("Fichier de territoire invalide")
    }
    try fm.copyItem(at: url, to: tmp)
    do { return (tmp, try Graph(tmp)) } catch {
      try? fm.removeItem(at: tmp)
      throw error
    }
  }
  func activate(_ tmp: URL) throws {
    guard rename(tmp.path, active.path) == 0 else {
      throw Problem("Activation impossible. Territoire précédent conservé.")
    }
  }
}
