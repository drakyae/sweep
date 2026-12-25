import SwiftUI

/// Which folder to clean. Nothing is read until you choose.
struct Welcome: View {
    @ObservedObject var desk: Desk
    private let folders: [(String, URL?, Glass)] = [
        ("Tutto il Mac", FileManager.default.homeDirectoryForCurrentUser, .all),
        ("Download", FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first, FileKind.video.glass),
        ("Documenti", FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first, FileKind.doc.glass)]

    var body: some View {
        VStack(spacing: 0) {
            Text("Quale cartella vuoi pulire?").font(.system(size: 46)).tracking(-1.6)
            Text("Un file alla volta.\nNiente viene eliminato: tutto passa dal Cestino.")
                .font(.system(size: 16)).lineSpacing(5).foregroundStyle(Ink.soft).multilineTextAlignment(.center).padding(.top, 10)
            HStack(spacing: 14) {
                ForEach(folders, id: \.0) { folder in
                    Pick(name: folder.0, glass: folder.2) { if let url = folder.1 { desk.open(url, picked: (folder.0, folder.2)) } }
                }
            }.padding(.top, 38).padding(.bottom, 26)
            Button { desk.pickFolder() } label: { Text("Scegli un'altra cartella").bigLabel() }.buttonStyle(.secondary)
            Text("oppure trascinala qui").font(.system(size: 14.5)).foregroundStyle(Ink.soft).padding(.top, 10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private struct Pick: View {
        let name: String
        let glass: Glass
        let action: () -> Void
        @State private var hover = false
        var body: some View {
            Button(action: action) {
                VStack(spacing: 24) {
                    Folder(glass: glass, scale: 0.88, open: hover).tracked("pick \(name)")
                    Text(name).font(.system(size: 16, weight: .semibold))
                }.frame(width: 216, height: 252)
            }
            .buttonStyle(Press(fill: .white, over: Color(hex: 0xfbfbfa), radius: 24)).onHover { hover = $0 }
        }
    }
}

struct Weighing: View {
    @ObservedObject var desk: Desk
    var body: some View {
        let part = desk.weighed.total == 0 ? 0 : Double(desk.weighed.done) / Double(desk.weighed.total)
        VStack(spacing: 0) {
            Folder(glass: desk.picked?.glass ?? FileKind.video.glass, scale: 1.3)
                .arriving(from: desk.picked.flatMap { Frames.all["pick \($0.key)"] }).padding(.bottom, 30)
            Text("Sto pesando \(desk.folderName == "Tutto il Mac" ? "tutto il Mac" : desk.folderName)").font(.system(size: 34)).tracking(-1.2)
            Text("\(desk.weighed.done) di \(desk.weighed.total)").font(.system(size: 16)).monospacedDigit().foregroundStyle(Ink.soft).padding(.top, 10)
            Capsule().fill(Color(hex: 0xd5d5d1)).frame(width: 260, height: 10)
                .overlay(alignment: .leading) { Capsule().fill(Ink.text).frame(width: 260 * part) }
                .clipShape(.capsule).padding(.top, 24).animation(.tint, value: part)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Nothing to list: the folder is empty, or the Mac keeps it closed.
struct Nothing<Buttons: View>: View {
    let glass: Glass
    var symbol: String?
    let title: String
    let text: String
    @ViewBuilder let buttons: Buttons

    var body: some View {
        VStack(spacing: 0) {
            Folder(glass: glass, symbol: symbol, symbolColor: .white).padding(.bottom, 26)
            Text(title).font(.system(size: 38)).tracking(-1.4).lineLimit(1).minimumScaleFactor(0.6)
            Text(text).font(.system(size: 15)).foregroundStyle(Ink.soft).padding(.top, 6).padding(.bottom, 20)
            HStack(spacing: 10) { buttons }
        }
        .padding(.horizontal, 30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: 0xebebe9), in: .rect(cornerRadius: 16, style: .continuous))
    }
}

struct DropVeil: View {
    var body: some View {
        VStack(spacing: 26) {
            Folder(glass: FileKind.video.glass, scale: 1.3, open: true)
            Text("Rilascia per aprirla").font(.system(size: 30)).tracking(-0.9)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Ink.active, in: .rect(cornerRadius: 18, style: .continuous)).padding(14).allowsHitTesting(false)
    }
}
