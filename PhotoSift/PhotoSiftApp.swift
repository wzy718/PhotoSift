import SwiftUI

@main
struct PhotoSiftApp: App {
    @State private var library = PhotoLibraryStore()

    var body: some Scene {
        WindowGroup {
            AppShellView()
                .environment(library)
        }
        .commands {
            CommandGroup(after: .newItem) {
                Button("导入文件夹...") {
                    library.presentFolderImporter()
                }
                .keyboardShortcut("i", modifiers: [.command])
            }
        }
    }
}

