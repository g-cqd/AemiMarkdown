internal import AemiKernel

/// Growable byte output buffer backed by `AemiKernel.Arena<UInt8>`.
typealias OutputBuffer = Arena<UInt8>

extension Arena where Element == UInt8 {
    static func += (lhs: inout Arena<UInt8>, rhs: StaticString) { lhs.append(rhs) }

    @_disfavoredOverload
    static func += (lhs: inout Arena<UInt8>, rhs: String) { lhs.append(rhs) }
}
