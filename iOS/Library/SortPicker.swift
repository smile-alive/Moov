import SwiftUI

struct SortPicker: View {
    @Binding var sort: LibrarySort

    var body: some View {
        Picker("Sort By", selection: $sort) {
            ForEach(LibrarySort.allCases) { option in
                Text(option.title).tag(option)
            }
        }
    }
}
