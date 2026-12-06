import Foundation

extension Wire.ShownFile: Identifiable {}

extension Wire.ShownFile {
    /// Its versions, first to last: version 1 is the first Kumo showed, as Kumo counts them when
    /// it names one.
    public var ordered: [Wire.FileVersion] { versions.sorted { $0.at < $1.at } }

    /// The newest version's number.
    public var latest: Int { max(1, versions.count) }

    /// A version by its number, from 1; `nil` for one the server doesn't have.
    public func version(_ number: Int) -> Wire.FileVersion? {
        let ordered = ordered
        return ordered.indices.contains(number - 1) ? ordered[number - 1] : nil
    }
}
