import SwiftUI
import Photos

// Souvenirs du jour (Mac) : photos prises le même jour du calendrier les années
// précédentes. On trie par swipe, on relit un récapitulatif, puis on valide :
// les photos choisies partent dans « Supprimés récemment ».
//
// Options (ligne de commande) :
//   --liste          affiche les photos trouvées puis quitte (ne supprime rien)
//   --simulation     l'appli marche normalement mais ne supprime jamais rien
//   --date MM-JJ     autre jour que celui d'aujourd'hui (ex. --date 12-20)

enum Choix { case garder, supprimer }

struct Souvenir: Identifiable {
    let id: String
    let asset: PHAsset
    let date: Date
}

enum Phase { case chargement, refuse, vide, tri, recap, termine }

@MainActor
final class Modele: ObservableObject {
    @Published var phase = Phase.chargement
    @Published var souvenirs: [Souvenir] = []
    @Published var choix: [String: Choix] = [:]
    @Published var index = 0
    @Published var message = ""

    let args = CommandLine.arguments
    var simulation: Bool { args.contains("--simulation") }
    var modeListe: Bool { args.contains("--liste") }

    var mois: Int
    var jour: Int

    init() {
        let cal = Calendar.current
        let maintenant = Date()
        var m = cal.component(.month, from: maintenant)
        var j = cal.component(.day, from: maintenant)
        if let i = CommandLine.arguments.firstIndex(of: "--date"), i + 1 < CommandLine.arguments.count {
            let p = CommandLine.arguments[i + 1].split(separator: "-").compactMap { Int($0) }
            if p.count == 2 { m = p[0]; j = p[1] }
        }
        mois = m
        jour = j
    }

    func demarrer() {
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { statut in
            Task { @MainActor in
                guard statut == .authorized || statut == .limited else {
                    if self.modeListe { print("ACCES REFUSE A PHOTOS"); exit(2) }
                    self.phase = .refuse
                    return
                }
                self.chercher()
            }
        }
    }

    func chercher() {
        let cal = Calendar.current
        let annee = cal.component(.year, from: Date())
        var trouves: [Souvenir] = []
        for y in stride(from: annee - 1, through: 1995, by: -1) {
            var c = DateComponents()
            c.year = y; c.month = mois; c.day = jour
            guard let debut = cal.date(from: c),
                  cal.component(.day, from: debut) == jour,   // saute le 29 février des années non bissextiles
                  let fin = cal.date(byAdding: .day, value: 1, to: debut) else { continue }
            let o = PHFetchOptions()
            o.predicate = NSPredicate(format: "creationDate >= %@ AND creationDate < %@", debut as NSDate, fin as NSDate)
            o.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
            PHAsset.fetchAssets(with: o).enumerateObjects { a, _, _ in
                trouves.append(Souvenir(id: a.localIdentifier, asset: a, date: a.creationDate ?? debut))
            }
        }
        souvenirs = trouves

        if modeListe {
            let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm"
            print("Jour cherché : \(String(format: "%02d-%02d", mois, jour)) — \(trouves.count) photo(s)")
            for s in trouves {
                let nom = PHAssetResource.assetResources(for: s.asset).first?.originalFilename ?? "?"
                let type = s.asset.mediaType == .video ? "vidéo" : "photo"
                print("\(f.string(from: s.date))  \(nom)  \(type)")
            }
            exit(0)
        }
        phase = trouves.isEmpty ? .vide : .tri
    }

    func noter(_ c: Choix) {
        guard index < souvenirs.count else { return }
        choix[souvenirs[index].id] = c
        index += 1
        if index >= souvenirs.count { phase = .recap }
    }

    func retour() {
        if index > 0 { index -= 1 }
    }

    func etat(_ s: Souvenir) -> Choix { choix[s.id] ?? .garder }

    func basculer(_ s: Souvenir) {
        choix[s.id] = (etat(s) == .supprimer) ? .garder : .supprimer
    }

    var nbASupprimer: Int { souvenirs.filter { etat($0) == .supprimer }.count }

    func valider() {
        let cibles = souvenirs.filter { etat($0) == .supprimer }.map { $0.asset }
        guard !cibles.isEmpty else { return }
        if simulation {
            message = "SIMULATION : \(cibles.count) photo(s) auraient été envoyées dans Supprimés récemment. Rien n'a été supprimé."
            phase = .termine
            return
        }
        PHPhotoLibrary.shared().performChanges({
            PHAssetChangeRequest.deleteAssets(cibles as NSArray)
        }) { ok, erreur in
            Task { @MainActor in
                if ok {
                    self.message = "\(cibles.count) photo(s) envoyées dans « Supprimés récemment » (récupérables 30 jours)."
                } else {
                    self.message = "Rien n'a été supprimé" + (erreur.map { " : \($0.localizedDescription)" } ?? " (tu as refusé ou annulé).")
                }
                self.phase = .termine
            }
        }
    }
}

// MARK: - Image

@MainActor
final class Chargeur: ObservableObject {
    @Published var image: NSImage?
    private var demande: PHImageRequestID?

    func charger(_ asset: PHAsset, taille: CGSize) {
        let echelle = NSScreen.main?.backingScaleFactor ?? 2
        let cible = CGSize(width: max(taille.width, 50) * echelle, height: max(taille.height, 50) * echelle)
        let o = PHImageRequestOptions()
        o.deliveryMode = .opportunistic
        o.isNetworkAccessAllowed = true
        o.resizeMode = .fast
        demande = PHImageManager.default().requestImage(for: asset, targetSize: cible, contentMode: .aspectFit, options: o) { img, _ in
            if let img = img { Task { @MainActor in self.image = img } }
        }
    }

    deinit {
        if let d = demande { PHImageManager.default().cancelImageRequest(d) }
    }
}

struct Vignette: View {
    let asset: PHAsset
    let taille: CGSize
    var remplir = false
    @StateObject private var chargeur = Chargeur()

    var body: some View {
        ZStack {
            Color.gray.opacity(0.15)
            if let image = chargeur.image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: remplir ? .fill : .fit)
            } else {
                ProgressView()
            }
        }
        .frame(width: taille.width, height: taille.height)
        .clipped()
        .onAppear { chargeur.charger(asset, taille: taille) }
    }
}

// MARK: - Tri par swipe

struct TriView: View {
    @ObservedObject var m: Modele
    @State private var decalage: CGSize = .zero
    @FocusState private var focus: Bool

    func fr(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = "EEEE d MMMM yyyy 'à' HH:mm"
        return f.string(from: d)
    }

    func decider(_ c: Choix) {
        withAnimation(.easeOut(duration: 0.15)) { decalage = .zero }
        m.noter(c)
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("\(min(m.index + 1, m.souvenirs.count)) / \(m.souvenirs.count)")
                    .font(.headline).monospacedDigit()
                Spacer()
                Button("Aller au récapitulatif") { m.phase = .recap }
            }
            if m.index < m.souvenirs.count {
                let s = m.souvenirs[m.index]
                GeometryReader { g in
                    ZStack {
                        Vignette(asset: s.asset, taille: CGSize(width: g.size.width, height: g.size.height))
                            .id(s.id)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .overlay(alignment: .topLeading) {
                                if decalage.width < -40 { etiquette("SUPPRIMER", .red) }
                            }
                            .overlay(alignment: .topTrailing) {
                                if decalage.width > 40 { etiquette("GARDER", .green) }
                            }
                            .offset(x: decalage.width, y: decalage.height * 0.2)
                            .rotationEffect(.degrees(Double(decalage.width) / 25))
                            .gesture(
                                DragGesture()
                                    .onChanged { decalage = $0.translation }
                                    .onEnded { v in
                                        if v.translation.width > 140 { decider(.garder) }
                                        else if v.translation.width < -140 { decider(.supprimer) }
                                        else { withAnimation(.spring) { decalage = .zero } }
                                    }
                            )
                    }
                    .frame(width: g.size.width, height: g.size.height)
                }
                Text(fr(s.date)).font(.title3)
                HStack(spacing: 24) {
                    Button { decider(.supprimer) } label: {
                        Label("Supprimer  ←", systemImage: "trash").frame(width: 150)
                    }.tint(.red)
                    Button { m.retour() } label: {
                        Label("Retour  Z", systemImage: "arrow.uturn.backward")
                    }.disabled(m.index == 0)
                    Button { decider(.garder) } label: {
                        Label("Garder  →", systemImage: "checkmark").frame(width: 150)
                    }.tint(.green)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
        }
        .padding()
        .focusable()
        .focused($focus)
        .focusEffectDisabled()
        .onAppear { focus = true }
        .onKeyPress(.leftArrow) { decider(.supprimer); return .handled }
        .onKeyPress(.rightArrow) { decider(.garder); return .handled }
        .onKeyPress("z") { m.retour(); return .handled }
    }

    func etiquette(_ texte: String, _ couleur: Color) -> some View {
        Text(texte)
            .font(.system(size: 34, weight: .heavy))
            .foregroundStyle(couleur)
            .padding(8)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(couleur, lineWidth: 4))
            .padding(24)
    }
}

// MARK: - Récapitulatif

struct RecapView: View {
    @ObservedObject var m: Modele

    var parAnnee: [(Int, [Souvenir])] {
        let cal = Calendar.current
        let groupes = Dictionary(grouping: m.souvenirs) { cal.component(.year, from: $0.date) }
        return groupes.keys.sorted(by: >).map { ($0, groupes[$0]!) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading) {
                    Text("Récapitulatif").font(.title.bold())
                    Text("Clique une photo pour changer son statut. Rouge = sera supprimée, vert = gardée.")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if m.index < m.souvenirs.count {
                    Button("Reprendre le tri") { m.phase = .tri }
                }
            }
            .padding()
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16, pinnedViews: []) {
                    ForEach(parAnnee, id: \.0) { annee, liste in
                        Text(String(annee)).font(.title2.bold()).padding(.horizontal)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                            ForEach(liste) { s in cellule(s) }
                        }.padding(.horizontal)
                    }
                }.padding(.vertical)
            }
            Divider()
            HStack {
                Text("\(m.nbASupprimer) à supprimer · \(m.souvenirs.count - m.nbASupprimer) gardée(s)")
                    .font(.headline)
                Spacer()
                Button {
                    m.valider()
                } label: {
                    Label("Valider la sélection", systemImage: "checkmark.circle.fill")
                        .font(.headline).padding(.horizontal, 12)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .controlSize(.large)
                .disabled(m.nbASupprimer == 0)
            }
            .padding()
        }
    }

    func cellule(_ s: Souvenir) -> some View {
        let supprime = m.etat(s) == .supprimer
        return Vignette(asset: s.asset, taille: CGSize(width: 150, height: 150), remplir: true)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .opacity(supprime ? 0.55 : 1)
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(supprime ? Color.red : Color.green, lineWidth: 4))
            .overlay(alignment: .topTrailing) {
                Image(systemName: supprime ? "trash.circle.fill" : "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.white, supprime ? .red : .green)
                    .padding(6)
            }
            .contentShape(Rectangle())
            .onTapGesture { m.basculer(s) }
    }
}

// MARK: - Racine

struct Racine: View {
    @ObservedObject var m: Modele

    var body: some View {
        Group {
            switch m.phase {
            case .chargement: ProgressView("Recherche des photos…")
            case .refuse:
                texte("Accès à Photos refusé. Autorise-le dans Réglages Système → Confidentialité et sécurité → Photos.")
            case .vide:
                texte("Aucune photo prise un \(m.jour)/\(m.mois) les années précédentes.")
            case .tri: TriView(m: m)
            case .recap: RecapView(m: m)
            case .termine:
                VStack(spacing: 20) {
                    Text(m.message).font(.title3).multilineTextAlignment(.center)
                    Button("Quitter") { NSApp.terminate(nil) }.controlSize(.large)
                }.padding(40)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    func texte(_ t: String) -> some View {
        Text(t).font(.title3).multilineTextAlignment(.center).padding(40)
    }
}

@main
struct SouvenirsApp: App {
    @StateObject private var m = Modele()

    var body: some Scene {
        WindowGroup("Souvenirs du jour") {
            Racine(m: m)
                .frame(minWidth: 820, minHeight: 720)
                .onAppear {
                    NSApp.activate(ignoringOtherApps: true)
                    m.demarrer()
                }
        }
    }
}
