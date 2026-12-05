import AriKit
import SwiftUI

/// Connecting the Mac to your box: the phone's own connect screen, an address and a token or a
/// pairing code from `ito pair`, in a window of its own size. A pairing link opened on the Mac, or
/// pasted as the address, fills both in.
struct ConnectWindow: View {
    let model: KumoModel

    var body: some View {
        ConnectView(
            address: model.lastAddress, pairing: model.pairing,
            cancel: model.session == nil ? nil : { model.pairing = nil },
            connected: model.connected
        )
        .id(model.pairing?.code)
        .frame(minWidth: 460, minHeight: 580)
        .background(Color.ariBackground)
    }
}
