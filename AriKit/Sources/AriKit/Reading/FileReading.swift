import Foundation

extension Wire.ShownFile: Identifiable {}

extension Wire.ShownFile {
    /// Its versions, first to last, by their numbers.
    public var ordered: [Wire.FileVersion] { versions.sorted { $0.version < $1.version } }

    /// The newest version's number.
    public var latest: Int { versions.map(\.version).max() ?? 1 }

    /// A version by its number; `nil` for one the server doesn't have.
    public func version(_ number: Int) -> Wire.FileVersion? {
        versions.first { $0.version == number }
    }
}
