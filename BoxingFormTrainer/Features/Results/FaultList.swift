import SwiftUI

/// The faults from one session, most frequent first, with how to fix each.
struct FaultList: View {
    let faults: [FaultCount]

    var body: some View {
        if faults.isEmpty {
            Label("Clean round. No mistakes detected.", systemImage: "checkmark.seal.fill")
                .foregroundStyle(.green)
        } else {
            ForEach(faults.sorted { $0.count > $1.count }, id: \.code) { fault in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(fault.code.title).font(.headline)
                        Spacer()
                        Text("\(fault.count)×")
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(.red)
                    }
                    Text(fault.code.fix)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
        }
    }
}
