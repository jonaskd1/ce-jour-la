import SwiftUI
import Photos
import AVKit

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

enum Phase { case chargement, refuse, tri, recap, bilan }

@MainActor
final class Modele: ObservableObject {
    @Published var phase = Phase.chargement
    @Published var souvenirs: [Souvenir] = []
    @Published var choix: [String: Choix] = [:]
    /// Coups de cœur (favoris de Photos), et ceux posés par l'appli depuis son ouverture.
    @Published var coeurs: Set<String> = []
    private var coeursAjoutes: Set<String> = []
    @Published var index = 0
    @Published var message = ""
    @Published var jours: [String: Int] =
        (UserDefaults.standard.dictionary(forKey: "jours") as? [String: Int]) ?? [:]
    /// Volume supprimé par jour, en octets.
    @Published var octetsJour: [String: Int] =
        (UserDefaults.standard.dictionary(forKey: "octetsJour") as? [String: Int]) ?? [:]
    /// Nombre de photos soumises au tri, par jour.
    @Published var vuesJour: [String: Int] =
        (UserDefaults.standard.dictionary(forKey: "vuesJour") as? [String: Int]) ?? [:]
    @Published var bilan: [String: [String: Int]] =
        (UserDefaults.standard.dictionary(forKey: "bilan") as? [String: [String: Int]]) ?? [:]

    let args = CommandLine.arguments
    var simulation: Bool { args.contains("--simulation") }
    var modeListe: Bool { args.contains("--liste") }

    var mois: Int
    var jour: Int
    /// Jour en cours de tri (AAAA-MM-JJ) : aujourd'hui, ou un jour manqué qu'on rattrape.
    @Published var cleTri = Modele.cleDuJour
    var rattrapage: Bool { cleTri != Self.cleDuJour }
    private var premierChargement = true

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
        // Lancé à l'ouverture de session : si le tri du jour est déjà fait, on se tait.
        let sortir = CommandLine.arguments.contains("--connexion") && dejaFait
        // « --icone » : ne fait que redessiner l'icône (appelé après chaque construction).
        if sortir || CommandLine.arguments.contains("--icone") {
            NSWorkspace.shared.setIcon(Self.iconeDuJour(jour: j, mois: m), forFile: Bundle.main.bundlePath, options: [])
            exit(0)
        }
    }

    // « 20 décembre » : le jour cherché
    var libelleJour: String {
        var c = DateComponents(); c.year = 2024; c.month = mois; c.day = jour   // 2024 : bissextile, accepte le 29 fév.
        let f = DateFormatter(); f.locale = Locale(identifier: "fr_FR"); f.dateFormat = "d MMMM"
        return Calendar.current.date(from: c).map { f.string(from: $0) } ?? "\(jour)/\(mois)"
    }

    // Icône du Dock : les trois photos + un disque qui affiche le jour, comme un calendrier.
    static func iconeDuJour(jour: Int, mois: Int) -> NSImage {
        let f = DateFormatter(); f.locale = Locale(identifier: "fr_FR"); f.dateFormat = "MMM"
        var c = DateComponents(); c.year = 2024; c.month = mois; c.day = 1
        let moisCourt = String((Calendar.current.date(from: c).map { f.string(from: $0) } ?? "").uppercased().replacingOccurrences(of: ".", with: "").prefix(3))
        f.dateFormat = "MMMM"
        let moisLong = (Calendar.current.date(from: c).map { f.string(from: $0) } ?? "").uppercased()
        var cj = DateComponents(); cj.year = Calendar.current.component(.year, from: Date()); cj.month = mois; cj.day = jour
        f.dateFormat = "EEEE"
        let jourSemaine = Calendar.current.date(from: cj).map { f.string(from: $0) } ?? ""
        _ = moisLong; _ = jourSemaine
        return NSImage(size: NSSize(width: 1024, height: 1024), flipped: false) { _ in
            let ctx = NSGraphicsContext.current!.cgContext
            func col(_ hex: UInt32) -> NSColor {
                NSColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                        blue: CGFloat(hex & 255) / 255, alpha: 1)
            }
            let fond = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 24, color: NSColor.black.withAlphaComponent(0.35).cgColor)
            col(0x2a1a5e).setFill(); fond.fill()
            ctx.restoreGState()
            ctx.saveGState()
            fond.addClip()
            NSGradient(colors: [col(0x24175a), col(0x7b2d8e), col(0xf0645a), col(0xffb457)],
                       atLocations: [0, 0.38, 0.72, 1], colorSpace: .deviceRGB)!
                .draw(in: NSRect(x: 100, y: 100, width: 824, height: 824), angle: 62)
            func polaroid(_ cx: CGFloat, _ cy: CGFloat, _ angle: CGFloat, _ haut: UInt32, _ bas: UInt32, scene: Bool,
                          w: CGFloat = 380, h: CGFloat = 460) {
                let k = w / 380
                ctx.saveGState()
                ctx.translateBy(x: cx, y: cy)
                ctx.rotate(by: angle * .pi / 180)
                let cadre = NSBezierPath(roundedRect: NSRect(x: -w / 2, y: -h / 2, width: w, height: h), xRadius: 20, yRadius: 20)
                ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 28, color: NSColor.black.withAlphaComponent(0.38).cgColor)
                col(0xfffaf2).setFill(); cadre.fill()
                ctx.setShadow(offset: .zero, blur: 0, color: nil)
                let zone = NSRect(x: -w / 2 + 26 * k, y: -h / 2 + 96 * k, width: w - 52 * k, height: h - 122 * k)
                ctx.saveGState()
                NSBezierPath(roundedRect: zone, xRadius: 10, yRadius: 10).addClip()
                NSGradient(colors: [col(bas), col(haut)])!.draw(in: zone, angle: 90)
                if scene {
                    col(0xfff3b0).setFill()
                    NSBezierPath(ovalIn: NSRect(x: zone.midX - 40 * k, y: zone.midY + 50 * k, width: 100 * k, height: 100 * k)).fill()
                    let m1 = NSBezierPath()
                    m1.move(to: NSPoint(x: zone.minX - 10, y: zone.minY))
                    m1.line(to: NSPoint(x: zone.minX + 130 * k, y: zone.minY + 190 * k))
                    m1.line(to: NSPoint(x: zone.minX + 260 * k, y: zone.minY)); m1.close()
                    col(0x3b2a6b).setFill(); m1.fill()
                    let m2 = NSBezierPath()
                    m2.move(to: NSPoint(x: zone.minX + 150 * k, y: zone.minY))
                    m2.line(to: NSPoint(x: zone.minX + 290 * k, y: zone.minY + 140 * k))
                    m2.line(to: NSPoint(x: zone.maxX + 10, y: zone.minY)); m2.close()
                    col(0x562f7c).setFill(); m2.fill()
                }
                ctx.restoreGState()
                ctx.restoreGState()
            }
            polaroid(410, 545, -6, 0xffc08a, 0x7aa6e0, scene: true, w: 540, h: 650)
            // feuille de calendrier, devant, avec le jour en grand
            func texte(_ t: String, _ taille: CGFloat, _ couleur: NSColor, _ cx: CGFloat, _ cy: CGFloat, _ poids: NSFont.Weight = .heavy) {
                let at: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: taille, weight: poids), .foregroundColor: couleur]
                let sz = (t as NSString).size(withAttributes: at)
                (t as NSString).draw(at: NSPoint(x: cx - sz.width / 2, y: cy - sz.height / 2), withAttributes: at)
            }
            ctx.saveGState()
            ctx.translateBy(x: 668, y: 340)
            ctx.rotate(by: 5 * .pi / 180)
            let cw: CGFloat = 400, ch: CGFloat = 440
            let carte = NSBezierPath(roundedRect: NSRect(x: -cw / 2, y: -ch / 2, width: cw, height: ch), xRadius: 40, yRadius: 40)
            ctx.setShadow(offset: CGSize(width: 0, height: -16), blur: 32, color: NSColor.black.withAlphaComponent(0.45).cgColor)
            col(0xfffaf2).setFill(); carte.fill()
            ctx.setShadow(offset: .zero, blur: 0, color: nil)
            ctx.saveGState()
            carte.addClip()
            let bandeau = NSRect(x: -cw / 2, y: ch / 2 - 140, width: cw, height: 140)
            NSGradient(colors: [col(0xf0584a), col(0xd63a3a)])!.draw(in: bandeau, angle: -90)
            ctx.restoreGState()
            col(0xfffaf2).setFill()
            for dx in [-95.0, 95.0] {
                NSBezierPath(ovalIn: NSRect(x: CGFloat(dx) - 16, y: ch / 2 - 36, width: 32, height: 32)).fill()
            }
            texte(moisCourt, 112, .white, 0, ch / 2 - 82)
            texte(String(jour), 270, col(0x3b1f6b), 0, -ch / 2 + 148)
            ctx.restoreGState()
            ctx.restoreGState()
            return true
        }
    }

    static var cleDuJour: String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }
    var dejaFait: Bool { UserDefaults.standard.string(forKey: "dernierTri") == Self.cleDuJour }
    func marquerFait() {
        guard !simulation else { return }
        // Rattraper un jour passé ne dit pas que celui d'aujourd'hui est fait.
        if !rattrapage { UserDefaults.standard.set(cleTri, forKey: "dernierTri") }
        // Soumises = celles à l'écran + celles déjà supprimées plus tôt dans la journée.
        let vues = souvenirs.count + (jours[cleTri] ?? 0)
        vuesJour[cleTri] = max(vuesJour[cleTri] ?? 0, vues)
        UserDefaults.standard.set(vuesJour, forKey: "vuesJour")
        ajouterAuJour(0)
    }

    // Historique par jour de tri (calendrier) : absent = pas de tri, 0 = trié sans rien supprimer.
    func ajouterAuJour(_ photos: Int, octets: Int = 0) {
        jours[cleTri, default: 0] += photos
        UserDefaults.standard.set(jours, forKey: "jours")
        if octets > 0 {
            octetsJour[cleTri, default: 0] += octets
            UserDefaults.standard.set(octetsJour, forKey: "octetsJour")
        }
    }

    func demarrer() {
        if !simulation { Self.purgerMiniatures(dans: Self.dossierSupprimees) }
        let icone = Self.iconeDuJour(jour: jour, mois: mois)
        if let i = args.firstIndex(of: "--png"), i + 1 < args.count {   // essai : écrit l'icône du jour puis quitte
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8,
                                       samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                       colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            icone.draw(in: NSRect(x: 0, y: 0, width: 1024, height: 1024))
            NSGraphicsContext.restoreGraphicsState()
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: args[i + 1]))
            exit(0)
        }
        NSApp.applicationIconImage = icone                                   // Dock, tant que l'appli tourne
        NSWorkspace.shared.setIcon(icone, forFile: Bundle.main.bundlePath, options: [])  // Finder / Dock au repos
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

    func chercher(retri: Bool = false) {
        let cal = Calendar.current
        let annee = Int(cleTri.prefix(4)) ?? cal.component(.year, from: Date())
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
        coeurs = Set(trouves.filter { $0.asset.isFavorite }.map { $0.id })

        if modeListe {
            let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm"
            print("Jour cherché : \(String(format: "%02d-%02d", mois, jour)) — \(trouves.count) photo(s)")
            for s in trouves {
                let nom = PHAssetResource.assetResources(for: s.asset).first?.originalFilename ?? "?"
                let type = s.asset.mediaType == .video ? "vidéo" : "photo"
                print("\(f.string(from: s.date))  \(nom)  \(type)  \(Modele.octets(s.asset)) octets  miniature=\(Modele.miniature(s.asset)?.count ?? -1) octets")
            }
            exit(0)
        }
        relireMarques()
        let aLaConnexion = premierChargement && args.contains("--connexion")
        premierChargement = false
        if trouves.isEmpty {
            index = 0
            message = retri || (jours[cleTri] ?? 0) > 0 ? "Plus aucune photo à retrier pour le \(libelleJour)."
                            : "Aucune photo prise un \(libelleJour) les années précédentes."
            marquerFait()
            if aLaConnexion { exit(0) }
            phase = .bilan
        } else if retri || (dejaFait && !rattrapage && !args.contains("--date")) {
            index = souvenirs.count
            phase = retri ? .recap : .bilan
        } else {
            phase = .tri
        }
    }

    func noter(_ c: Choix) {
        guard index < souvenirs.count else { return }
        marquer(souvenirs[index], c)
        index += 1
        if index >= souvenirs.count { versRecap() }
    }

    // La première passe est finie : le tri du jour compte comme fait.
    func versRecap() {
        // Un jour rattrapé ne compte qu'une fois validé : sinon la case rouge disparaît trop tôt.
        if index >= souvenirs.count && !rattrapage { marquerFait() }
        phase = .recap
    }

    static func octets(_ a: PHAsset) -> Int {
        let r = PHAssetResource.assetResources(for: a).first
        return (r?.value(forKey: "fileSize") as? Int) ?? 0
    }

    // Dossier où l'on garde une miniature de chaque photo supprimée.
    static var dossierSupprimees: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CeJourLa/supprimees", isDirectory: true)
    }

    // Miniature JPEG (400 px max) d'une photo ou d'une vidéo.
    static func miniature(_ a: PHAsset) -> Data? {
        let o = PHImageRequestOptions()
        o.isSynchronous = true
        o.deliveryMode = .highQualityFormat
        o.resizeMode = .exact
        o.isNetworkAccessAllowed = true
        var resultat: NSImage?
        PHImageManager.default().requestImage(for: a, targetSize: CGSize(width: 400, height: 400),
                                              contentMode: .aspectFit, options: o) { img, _ in resultat = img }
        guard let img = resultat, let tiff = img.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.7])
    }

    // Écrit les miniatures sur disque : un sous-dossier par mois de SUPPRESSION.
    static func sauverMiniatures(_ lot: [(Date, Bool, Data)], cle: String) {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let dossier = dossierSupprimees.appendingPathComponent(String(cle.prefix(7)), isDirectory: true)
        try? FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        for (i, (date, video, data)) in lot.enumerated() {
            let nom = "\(f.string(from: date))_\(i)\(video ? "_v" : "").jpg"
            try? data.write(to: dossier.appendingPathComponent(nom))
        }
    }

    // Comme « Supprimés récemment » : au bout de 30 jours, la miniature disparaît aussi.
    static func purgerMiniatures(dans dossier: URL, maintenant: Date = Date()) {
        let limite = maintenant.addingTimeInterval(-30 * 86400)
        let tout = FileManager.default.enumerator(at: dossier, includingPropertiesForKeys: [.contentModificationDateKey])
        while let u = tout?.nextObject() as? URL {
            guard u.pathExtension == "jpg",   // écrite au moment de la suppression
                  let d = try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                  d < limite else { continue }
            try? FileManager.default.removeItem(at: u)
        }
    }

    static func miniaturesDuMois(_ cle: String) -> [URL] {
        let dossier = dossierSupprimees.appendingPathComponent(cle, isDirectory: true)
        let fichiers = (try? FileManager.default.contentsOfDirectory(at: dossier, includingPropertiesForKeys: nil)) ?? []
        return fichiers.filter { $0.pathExtension == "jpg" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    // Les miniatures portent la date de la photo ; on ne trie que les photos du même jour
    // et du même mois qu'aujourd'hui, donc « -MM-JJ_ » désigne le jour du tri.
    static func miniaturesDuJour(_ cle: String) -> [URL] {
        let moisJour = "-" + cle.suffix(5) + "_"
        return miniaturesDuMois(String(cle.prefix(7))).filter { $0.lastPathComponent.dropFirst(4).hasPrefix(moisJour) }
    }

    func enregistrerBilan(photos: Int, octets: Int) {
        guard !simulation else { return }
        ajouterAuJour(photos, octets: octets)
        let cle = String(cleTri.prefix(7))   // AAAA-MM
        var e = bilan[cle] ?? ["n": 0, "o": 0]
        e["n", default: 0] += photos
        e["o", default: 0] += octets
        bilan[cle] = e
        UserDefaults.standard.set(bilan, forKey: "bilan")
    }

    func retour() {
        if index > 0 { index -= 1 }
    }

    func etat(_ s: Souvenir) -> Choix { choix[s.id] ?? .garder }

    func basculer(_ s: Souvenir) {
        marquer(s, etat(s) == .supprimer ? .garder : .supprimer)
    }

    func marquer(_ s: Souvenir, _ c: Choix) {
        // Une photo à jeter perd le cœur que l'appli venait de lui mettre (pas un ancien favori).
        if c == .supprimer && coeursAjoutes.contains(s.id) { aimer(s, false) }
        choix[s.id] = c
        sauverMarques()
    }

    func aUnCoeur(_ s: Souvenir) -> Bool { coeurs.contains(s.id) && etat(s) != .supprimer }

    // Le favori est écrit tout de suite dans Photos (rien en simulation).
    func aimer(_ s: Souvenir, _ oui: Bool) {
        guard coeurs.contains(s.id) != oui, s.asset.canPerform(.properties) else { return }
        if oui { coeurs.insert(s.id); coeursAjoutes.insert(s.id) }
        else { coeurs.remove(s.id); coeursAjoutes.remove(s.id) }
        guard !simulation else { return }
        PHPhotoLibrary.shared().performChanges({
            PHAssetChangeRequest(for: s.asset).isFavorite = oui
        }) { ok, _ in
            guard !ok else { return }
            Task { @MainActor in   // refusé par Photos : on remet l'affichage d'avant
                if oui { self.coeurs.remove(s.id) } else { self.coeurs.insert(s.id) }
            }
        }
    }

    // Garder + favori + photo suivante.
    func coupDeCoeur() {
        guard index < souvenirs.count else { return }
        aimer(souvenirs[index], true)
        noter(.garder)
    }

    var nbASupprimer: Int { souvenirs.filter { etat($0) == .supprimer }.count }

    // Photos cochées « à supprimer » aujourd'hui, pour les retrouver au lancement suivant.
    func sauverMarques() {
        guard !simulation else { return }
        var marques = (UserDefaults.standard.dictionary(forKey: "aSupprimer") as? [String: [String]]) ?? [:]
        let ids = choix.filter { $0.value == .supprimer }.map { $0.key }
        marques = marques.filter { $0.key >= String(Self.cleDuJour.prefix(4)) }   // ménage
        marques[cleTri] = ids.isEmpty ? nil : ids
        UserDefaults.standard.set(marques, forKey: "aSupprimer")
    }

    func relireMarques() {
        let marques = UserDefaults.standard.dictionary(forKey: "aSupprimer") as? [String: [String]]
        for id in marques?[cleTri] ?? [] { choix[id] = .supprimer }
    }

    // Change le jour trié (rattrapage, ou retour à aujourd'hui) et repart à zéro.
    func choisirJour(_ cle: String) {
        let p = cle.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return }
        cleTri = cle; mois = p[1]; jour = p[2]
        souvenirs = []; choix = [:]; index = 0; message = ""
    }

    // Tri d'aujourd'hui mis de côté pendant un rattrapage.
    private var enPause: (souvenirs: [Souvenir], choix: [String: Choix], coeurs: Set<String>, index: Int)?

    func rattraper(_ cle: String) {
        if !rattrapage { enPause = (souvenirs, choix, coeurs, index) }
        choisirJour(cle)
        chercher()
    }

    /// Jours sautés depuis la première utilisation (ils sont rouges dans le calendrier).
    func manque(_ cle: String) -> Bool {
        guard let premier = jours.keys.min() else { return false }
        return cle > premier && cle < Self.cleDuJour && jours[cle] == nil
    }

    // Depuis le bilan : repart de la sélection du jour. La liste est relue dans Photos,
    // pour ne jamais représenter (ni recompter) des photos déjà supprimées.
    func retrier() {
        message = ""
        if rattrapage {   // « Retrier » parle toujours d'aujourd'hui
            choisirJour(Self.cleDuJour)
            if let p = enPause, p.index < p.souvenirs.count {   // tri pas fini : on reprend où on en était
                (souvenirs, choix, coeurs, index) = (p.souvenirs, p.choix, p.coeurs, p.index)
                phase = .tri
                return
            }
            chercher(retri: dejaFait)
            return
        }
        if index < souvenirs.count { phase = .tri; return }   // tri pas fini : on continue
        chercher(retri: true)
    }

    func valider() {
        let cibles = souvenirs.filter { etat($0) == .supprimer }.map { $0.asset }
        if cibles.isEmpty {
            marquerFait()
            message = "Rien à supprimer. Le tri du \(libelleJour) est terminé."
            phase = .bilan
            return
        }
        if simulation {
            message = "SIMULATION : \(pluriel(cibles.count, "photo")) à envoyer dans Supprimés récemment. Rien n'a été supprimé."
            phase = .bilan
            return
        }
        let cle = cleTri
        let poids = cibles.reduce(0) { $0 + Self.octets($1) }
        let lot: [(Date, Bool, Data)] = cibles.compactMap { a in
            guard let d = Self.miniature(a) else { return nil }
            return (a.creationDate ?? Date(), a.mediaType == .video, d)
        }
        PHPhotoLibrary.shared().performChanges({
            PHAssetChangeRequest.deleteAssets(cibles as NSArray)
        }) { ok, erreur in
            Task { @MainActor in
                if ok {
                    self.marquerFait()
                    self.enregistrerBilan(photos: cibles.count, octets: poids)
                    Self.sauverMiniatures(lot, cle: cle)
                    self.index = self.souvenirs.count
                    self.choix = [:]
                    self.sauverMarques()
                    self.message = "Envoyé dans « Supprimés récemment » : \(pluriel(cibles.count, "photo")) (à récupérer sous 30 jours si besoin)."
                } else {
                    self.message = "Rien n'a été supprimé" + (erreur.map { " : \($0.localizedDescription)" } ?? " (tu as refusé ou annulé).")
                }
                self.phase = .bilan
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

// MARK: - Lecteur vidéo

@MainActor
final class Lecteur: ObservableObject {
    @Published var player: AVPlayer?
    @Published var enLecture = false
    @Published var temps = 0.0
    @Published var duree = 0.0
    @Published var volume = 1.0
    @Published var muet = false
    private var observateur: Any?
    private var fin: NSObjectProtocol?

    func charger(_ asset: PHAsset) {
        arreter()
        duree = asset.duration
        let o = PHVideoRequestOptions()
        o.isNetworkAccessAllowed = true
        PHImageManager.default().requestPlayerItem(forVideo: asset, options: o) { item, _ in
            Task { @MainActor in
                guard let item = item else { return }
                let p = AVPlayer(playerItem: item)
                p.volume = Float(self.volume)
                p.isMuted = self.muet
                self.player = p
                self.observateur = p.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.1, preferredTimescale: 600), queue: .main) { t in
                    Task { @MainActor in self.temps = t.seconds }
                }
                self.fin = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { _ in
                    Task { @MainActor in
                        p.seek(to: .zero)
                        self.enLecture = false
                    }
                }
            }
        }
    }

    func basculer() {
        guard let p = player else { return }
        if enLecture { p.pause() } else { p.play() }
        enLecture.toggle()
    }

    func regler() {
        player?.volume = Float(volume)
        player?.isMuted = muet
    }

    func aller(_ secondes: Double) {
        player?.seek(to: CMTime(seconds: secondes, preferredTimescale: 600))
        temps = secondes
    }

    func arreter() {
        player?.pause()
        if let o = observateur { player?.removeTimeObserver(o) }
        if let f = fin { NotificationCenter.default.removeObserver(f) }
        observateur = nil; fin = nil
        player = nil
        enLecture = false
        temps = 0
        duree = 0
    }
}

struct VueLecteur: NSViewRepresentable {
    let player: AVPlayer
    func makeNSView(context: Context) -> AVPlayerView {
        let v = AVPlayerView()
        v.controlsStyle = .none
        v.player = player
        return v
    }
    func updateNSView(_ v: AVPlayerView, context: Context) { v.player = player }
}

func minutes(_ s: Double) -> String {
    let t = Int(max(s, 0).rounded())
    return String(format: "%d:%02d", t / 60, t % 60)
}

// MARK: - Colonne de miniatures

struct ColonneView: View {
    @ObservedObject var m: Modele
    let courant: Int?     // index surligné (nil dans le récapitulatif)
    let aller: (Int) -> Void

    var annees: [(Int, [(Int, Souvenir)])] {
        let cal = Calendar.current
        let tous = Array(m.souvenirs.enumerated()).map { ($0.offset, $0.element) }
        let g = Dictionary(grouping: tous) { cal.component(.year, from: $0.1.date) }
        return g.keys.sorted(by: >).map { ($0, g[$0]!) }
    }

    // Repère « peut-être un doublon » : une autre photo à moins de 2 minutes.
    func voisine(_ i: Int) -> Bool {
        let d = m.souvenirs[i].date
        if i > 0, abs(d.timeIntervalSince(m.souvenirs[i - 1].date)) < 120 { return true }
        if i + 1 < m.souvenirs.count, abs(d.timeIntervalSince(m.souvenirs[i + 1].date)) < 120 { return true }
        return false
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(annees, id: \.0) { annee, liste in
                        Text(String(annee))
                            .font(.system(size: 26, weight: .heavy))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 14)
                            .padding(.bottom, 2)
                        ForEach(liste, id: \.1.id) { i, s in
                            miniature(i, s).id(s.id)
                        }
                    }
                }
                .padding(10)
            }
            .onChange(of: courant) { _, nouveau in
                if let n = nouveau, n < m.souvenirs.count {
                    withAnimation { proxy.scrollTo(m.souvenirs[n].id, anchor: .center) }
                }
            }
        }
        .frame(width: 108)
        .background(Color.black.opacity(0.15))
    }

    func miniature(_ i: Int, _ s: Souvenir) -> some View {
        let c = m.choix[s.id]
        let actuel = (i == courant)
        let couleur: Color = c == .supprimer ? .red : (m.aUnCoeur(s) ? .pink : (c == .garder ? .green : .gray.opacity(0.4)))
        return Vignette(asset: s.asset, taille: CGSize(width: 80, height: 80), remplir: true)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .opacity(c == .supprimer ? 0.55 : 1)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(actuel ? Color.white : couleur, lineWidth: actuel ? 4 : 3))
            .overlay(alignment: .bottomLeading) {
                if s.asset.mediaType == .video {
                    Label(minutes(s.asset.duration), systemImage: "play.fill")
                        .font(.caption2.bold()).foregroundStyle(.white)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(.black.opacity(0.65), in: Capsule())
                        .padding(5)
                }
            }
            .overlay(alignment: .topTrailing) {
                if voisine(i) {
                    Text("≈").font(.caption.bold()).foregroundStyle(.white)
                        .padding(.horizontal, 5).background(.orange, in: Capsule()).padding(5)
                        .help("Une autre photo a été prise juste à côté : doublon possible")
                }
            }
            .overlay(alignment: .topLeading) {
                if m.aUnCoeur(s) {
                    Image(systemName: "heart.fill").font(.caption).foregroundStyle(.pink).padding(6)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { aller(i) }
            .contextMenu {
                Button("Supprimer") { m.marquer(s, .supprimer) }
                Button("Garder") { m.marquer(s, .garder) }
            }
    }
}

// MARK: - Tri par swipe

struct TriView: View {
    @ObservedObject var m: Modele
    @State private var decalage: CGSize = .zero
    @StateObject private var lecteur = Lecteur()
    @FocusState private var focus: Bool
    @State private var moniteur: Any?
    @State private var defile: CGFloat = 0

    // Trackpad : balayage horizontal à deux doigts, comme un swipe.
    func demarrerMoniteur() {
        guard moniteur == nil else { return }
        moniteur = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { e in
            guard m.phase == .tri,
                  defile != 0 || abs(e.scrollingDeltaX) > abs(e.scrollingDeltaY) * 1.2 else { return e }
            if e.phase == .began || e.phase == .changed {
                defile += e.scrollingDeltaX
                decalage = CGSize(width: defile, height: 0)
            } else if e.phase == .ended || e.phase == .cancelled {
                let d = defile
                defile = 0
                if d > 140 { decider(.garder) }
                else if d < -140 { decider(.supprimer) }
                else { withAnimation(.spring) { decalage = .zero } }
            }
            return nil
        }
    }

    func arreterMoniteur() {
        if let mo = moniteur { NSEvent.removeMonitor(mo) }
        moniteur = nil
    }

    func fr(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = "EEEE d MMMM yyyy 'à' HH:mm"
        return f.string(from: d)
    }

    func decider(_ c: Choix) {
        withAnimation(.easeOut(duration: 0.15)) { decalage = .zero }
        m.noter(c)
    }

    func aimer() {
        withAnimation(.easeOut(duration: 0.15)) { decalage = .zero }
        m.coupDeCoeur()
    }

    func recharger() {
        lecteur.arreter()
        if m.index < m.souvenirs.count, m.souvenirs[m.index].asset.mediaType == .video {
            lecteur.charger(m.souvenirs[m.index].asset)
        }
    }

    var estVideo: Bool {
        m.index < m.souvenirs.count && m.souvenirs[m.index].asset.mediaType == .video
    }

    var body: some View {
        HStack(spacing: 0) {
            ColonneView(m: m, courant: m.index) { i in m.index = i }
            Divider()
            principal
        }
        .focusable()
        .focused($focus)
        .focusEffectDisabled()
        .onAppear { focus = true; recharger(); demarrerMoniteur() }
        .onChange(of: m.index) { _, _ in recharger() }
        .onDisappear { lecteur.arreter(); arreterMoniteur() }
        .onKeyPress(.leftArrow) { decider(.supprimer); return .handled }
        .onKeyPress(.rightArrow) { decider(.garder); return .handled }
        .onKeyPress(.upArrow) { aimer(); return .handled }
        .onKeyPress("z") { m.retour(); return .handled }
        .onKeyPress(.space) { if estVideo { lecteur.basculer() }; return .handled }
    }

    var principal: some View {
        VStack(spacing: 12) {
            HStack {
                Text("\(min(m.index + 1, m.souvenirs.count)) / \(m.souvenirs.count)")
                    .font(.headline).monospacedDigit()
                Spacer()
                Text(m.libelleJour).font(.system(size: 30, weight: .heavy))
                if m.rattrapage { Text("rattrapage").font(.headline).foregroundStyle(.red) }
                Spacer()
                Button("Récapitulatif") { m.versRecap() }
            }
            if m.index < m.souvenirs.count {
                let s = m.souvenirs[m.index]
                GeometryReader { g in
                    ZStack {
                        ZStack {
                            Vignette(asset: s.asset, taille: g.size).id(s.id)
                            if estVideo, let p = lecteur.player {
                                VueLecteur(player: p).allowsHitTesting(false)
                            }
                        }
                        .frame(width: g.size.width, height: g.size.height)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .overlay(alignment: .topLeading) {
                            if decalage.width < -40 { etiquette("NON", .red) }
                        }
                        .overlay(alignment: .topTrailing) {
                            if decalage.width > 40 { etiquette("OK", .green) }
                        }
                        .overlay(alignment: .bottom) {
                            if decalage.height < -60 && abs(decalage.width) < 140 { etiquette("♥", .pink) }
                        }
                        .offset(x: decalage.width, y: decalage.height * 0.2)
                        .rotationEffect(.degrees(Double(decalage.width) / 25))
                        .gesture(
                            DragGesture()
                                .onChanged { decalage = $0.translation }
                                .onEnded { v in
                                    if v.translation.width > 140 { decider(.garder) }
                                    else if v.translation.width < -140 { decider(.supprimer) }
                                    else if v.translation.height < -140 { aimer() }
                                    else { withAnimation(.spring) { decalage = .zero } }
                                }
                        )
                    }
                    .frame(width: g.size.width, height: g.size.height)
                }
                if estVideo { controlesVideo }
                HStack(spacing: 6) {
                    if m.coeurs.contains(s.id) { Image(systemName: "heart.fill").foregroundStyle(.pink) }
                    Text(fr(s.date)).font(.title3)
                }
                HStack(alignment: .top, spacing: 28) {
                    rond("xmark", .red, "Supprimer", "←") { decider(.supprimer) }
                    rond("arrow.uturn.backward", .gray, "Retour", "Z") { m.retour() }
                        .disabled(m.index == 0)
                    rond("heart.fill", .pink, "Coup de cœur", "↑") { aimer() }
                    rond("checkmark", .green, "Garder", "→") { decider(.garder) }
                }
            }
        }
        .padding()
    }

    var controlesVideo: some View {
        HStack(spacing: 12) {
            Button { lecteur.basculer() } label: {
                Image(systemName: lecteur.enLecture ? "pause.fill" : "play.fill").frame(width: 22, height: 22)
            }
            .buttonStyle(.borderedProminent).buttonBorderShape(.circle).tint(.blue)
            .help("Lecture / pause (espace)")
            Slider(value: Binding(get: { min(lecteur.temps, max(lecteur.duree, 0.1)) },
                                  set: { lecteur.aller($0) }),
                   in: 0...max(lecteur.duree, 0.1))
            Text("\(minutes(lecteur.temps)) / \(minutes(lecteur.duree))")
                .font(.callout).monospacedDigit()
            Button {
                lecteur.muet.toggle(); lecteur.regler()
            } label: {
                Image(systemName: (lecteur.muet || lecteur.volume == 0) ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.bordered).buttonBorderShape(.circle)
            .help("Couper / remettre le son")
            Slider(value: Binding(get: { lecteur.muet ? 0 : lecteur.volume },
                                  set: { lecteur.volume = $0; lecteur.muet = false; lecteur.regler() }),
                   in: 0...1)
                .frame(width: 90)
        }
        .padding(.horizontal, 8)
    }

    func rond(_ icone: String, _ couleur: Color, _ nom: String, _ touche: String, _ action: @escaping () -> Void) -> some View {
        VStack(spacing: 4) {
            Button(action: action) {
                Image(systemName: icone).font(.title.bold()).frame(width: 44, height: 44)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.circle)
            .tint(couleur)
            Text("\(nom)  \(touche)").font(.caption).foregroundStyle(.secondary)
        }
        .frame(width: 90)
    }

    func etiquette(_ texte: String, _ couleur: Color) -> some View {
        Text(texte)
            .font(.system(size: 40, weight: .heavy))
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
                    Text("Récapitulatif · \(m.libelleJour)").font(.title.bold())
                    Text("Clique une photo pour changer son statut. Rouge = sera supprimée, vert = gardée, cœur = favori dans Photos.")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Bilan") { m.phase = .bilan }
                if m.index < m.souvenirs.count {
                    Button("Reprendre le tri") { m.phase = .tri }
                }
            }
            .padding()
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16, pinnedViews: []) {
                    ForEach(parAnnee, id: \.0) { annee, liste in
                        Text(String(annee)).font(.system(size: 30, weight: .heavy)).padding(.horizontal).padding(.top, 8)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                            ForEach(liste) { s in cellule(s) }
                        }.padding(.horizontal)
                    }
                }.padding(.vertical)
            }
            Divider()
            HStack {
                Text("\(m.nbASupprimer) à supprimer · \(pluriel(m.souvenirs.count - m.nbASupprimer, "gardée"))")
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
            .overlay(alignment: .topLeading) {
                Button {
                    let oui = !m.aUnCoeur(s)
                    if oui { m.marquer(s, .garder) }
                    m.aimer(s, oui)
                } label: {
                    Image(systemName: m.aUnCoeur(s) ? "heart.fill" : "heart")
                        .font(.title3).foregroundStyle(m.aUnCoeur(s) ? .pink : .white)
                        .shadow(color: .black, radius: 3).padding(8)
                }
                .buttonStyle(.plain)
                .help("Coup de cœur : la photo devient un favori dans Photos")
            }
    }
}

// MARK: - Bilan par mois

// Calendrier des 53 dernières semaines : plus la case est foncée en vert, plus on a supprimé.
func pluriel(_ n: Int, _ mot: String) -> String { "\(n) \(mot)\(n > 1 ? "s" : "")" }

struct CalendrierView: View {
    let jours: [String: Int]
    /// Texte de la pop : date, photos triées et supprimées, volume.
    let resume: (String) -> [String]
    let manque: (String) -> Bool
    let rattraper: (String) -> Void
    @State private var survol: (cle: String, col: Int, ligne: Int)?
    private let cote: CGFloat = 11

    static func couleur(_ n: Int?) -> Color {
        guard let n = n else { return Color.gray.opacity(0.18) }
        switch n {
        case 0: return Color.blue.opacity(0.55)
        case 1...4: return Color.green.opacity(0.3)
        case 5...14: return Color.green.opacity(0.5)
        case 15...29: return Color.green.opacity(0.72)
        default: return Color.green
        }
    }

    func caseJour(_ cle: String, col: Int, ligne: Int) -> some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(manque(cle) ? Color.red.opacity(0.75) : Self.couleur(jours[cle]))
            .frame(width: cote, height: cote)
            .onHover { dessus in
                if dessus && (jours[cle] != nil || manque(cle)) { survol = (cle, col, ligne) }
                else if survol?.cle == cle { survol = nil }
            }
            .onTapGesture { if manque(cle) { rattraper(cle) } }
    }

    @ViewBuilder var pop: some View {
        if let v = survol {
            let lignes = resume(v.cle)
            VStack(alignment: .leading, spacing: 2) {
                ForEach(lignes.indices, id: \.self) { i in
                    Text(lignes[i]).font(i == 0 ? .caption.bold() : .caption)
                }
            }
            .padding(8)
            .frame(width: 190, alignment: .leading)
            .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.5)))
            .shadow(radius: 6)
            .offset(x: min(max(CGFloat(v.col) * (cote + 2) - 90, 0), 53 * (cote + 2) - 190),
                    y: 14 + CGFloat(v.ligne + 1) * (cote + 2) + 4)
            .allowsHitTesting(false)
        }
    }

    var body: some View {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2   // lundi
        let aujourdhui = cal.startOfDay(for: Date())
        let lundi = cal.dateInterval(of: .weekOfYear, for: aujourdhui)!.start
        let debut = cal.date(byAdding: .weekOfYear, value: -52, to: lundi)!
        let cle = DateFormatter(); cle.dateFormat = "yyyy-MM-dd"
        let mois = DateFormatter(); mois.locale = Locale(identifier: "fr_FR"); mois.dateFormat = "MMM"

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 2) {
                ForEach(0..<53, id: \.self) { s in
                    let semaine = (0..<7).map { cal.date(byAdding: .day, value: s * 7 + $0, to: debut)! }
                    VStack(spacing: 2) {
                        Color.clear.frame(width: cote, height: 12)
                            .overlay(alignment: .leading) {
                                if let premier = semaine.first(where: { cal.component(.day, from: $0) == 1 }) {
                                    Text(mois.string(from: premier)).font(.system(size: 9))
                                        .foregroundStyle(.secondary).fixedSize()
                                }
                            }
                        ForEach(semaine.indices, id: \.self) { ligne in
                            let d = semaine[ligne]
                            if d > aujourdhui {
                                Color.clear.frame(width: cote, height: cote)
                            } else {
                                caseJour(cle.string(from: d), col: s, ligne: ligne)
                            }
                        }
                    }
                }
            }
            .overlay(alignment: .topLeading) { pop }
            .zIndex(1)
            HStack(spacing: 4) {
                carre(nil); Text("pas de tri")
                carre(0).padding(.leading, 8); Text("trié, rien supprimé")
                RoundedRectangle(cornerRadius: 2).fill(Color.red.opacity(0.75)).frame(width: cote, height: cote)
                    .padding(.leading, 8)
                Text("manqué : clique pour trier")
                Spacer()
                Text("moins")
                carre(1); carre(5); carre(15); carre(30)
                Text("plus")
            }
            .font(.caption).foregroundStyle(.secondary)
        }
    }

    func carre(_ n: Int?) -> some View {
        RoundedRectangle(cornerRadius: 2).fill(Self.couleur(n)).frame(width: cote, height: cote)
    }
}

struct GrilleSupprimees: View {
    let fichiers: [URL]

    func date(_ u: URL) -> String {
        // nom : AAAA-MM-JJ_HH-MM-SS_n[_v].jpg
        let p = u.lastPathComponent.prefix(10).split(separator: "-")
        guard p.count == 3 else { return "" }
        return "\(p[2])/\(p[1])/\(p[0])"
    }

    var body: some View {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 56), spacing: 6)], spacing: 6) {
                    ForEach(fichiers, id: \.self) { u in
                        VStack(spacing: 3) {
                            Group {
                                if let img = NSImage(contentsOf: u) {
                                    Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                                } else { Color.gray.opacity(0.2) }
                            }
                            .frame(width: 56, height: 56).clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(alignment: .bottomLeading) {
                                if u.lastPathComponent.hasSuffix("_v.jpg") {
                                    Image(systemName: "play.fill").font(.caption.bold()).foregroundStyle(.white)
                                        .padding(5).background(.black.opacity(0.6), in: Circle()).padding(4)
                                }
                            }
                            Text(date(u)).font(.caption).foregroundStyle(.secondary)
                        }
                        // Apple ne laisse aucune appli restaurer une photo : on ouvre Photos.
                        .contentShape(Rectangle())
                        .onTapGesture {
                            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/System/Applications/Photos.app"),
                                                               configuration: NSWorkspace.OpenConfiguration())
                        }
                        .help("Pour la récupérer : dans Photos, « Supprimés récemment » → Récupérer")
                    }
                }
    }
}

struct BilanView: View {
    @ObservedObject var m: Modele
    @State private var ouvert: String?

    func joli(_ cle: String) -> String {
        let p = cle.split(separator: "-").compactMap { Int($0) }
        guard p.count == 2 else { return cle }
        var c = DateComponents(); c.year = p[0]; c.month = p[1]; c.day = 1
        let f = DateFormatter(); f.locale = Locale(identifier: "fr_FR"); f.dateFormat = "LLLL yyyy"
        return Calendar.current.date(from: c).map { f.string(from: $0).capitalized } ?? cle
    }

    func taille(_ o: Int) -> String {
        if o == 0 { return "volume non enregistré" }
        return ByteCountFormatter.string(fromByteCount: Int64(o), countStyle: .file)
    }

    var body: some View {
        liste
            .padding(24)
            .frame(maxWidth: 760, maxHeight: .infinity)
    }

    func jolieDate(_ cle: String) -> String {
        let lecture = DateFormatter(); lecture.dateFormat = "yyyy-MM-dd"
        let long = DateFormatter(); long.locale = Locale(identifier: "fr_FR"); long.dateFormat = "d MMMM yyyy"
        return lecture.date(from: cle).map { long.string(from: $0) } ?? cle
    }

    func volume(_ cle: String) -> String {
        if (m.jours[cle] ?? 0) == 0 { return "0 octet" }
        return m.octetsJour[cle].map { taille($0) } ?? "volume non enregistré"
    }

    func resume(_ cle: String) -> [String] {
        if m.manque(cle) { return [jolieDate(cle), "Jour manqué", "Clique pour le trier"] }
        let supprimees = m.jours[cle] ?? 0
        let triees = m.vuesJour[cle].map { pluriel($0, "triée") } ?? "triées : non enregistré"
        return [jolieDate(cle), "\(triees) · \(pluriel(supprimees, "supprimée"))", volume(cle)]
    }

    func chiffres(_ cle: String) -> String {
        let supprimees = m.jours[cle] ?? 0
        return "\(pluriel(supprimees, "supprimée")) · \(volume(cle))"
    }

    // Soumises / gardées : seulement une fois le jour déplié.
    func detail(_ cle: String) -> String? {
        m.vuesJour[cle].map { "\(pluriel($0, "triée")) · \(pluriel($0 - (m.jours[cle] ?? 0), "gardée"))" }
    }

    // Les mois du bilan, plus ceux où tout a été gardé (absents du bilan).
    var mois: [String] {
        Set(m.bilan.keys).union(m.jours.keys.map { String($0.prefix(7)) }).sorted(by: >)
    }

    // Total sur 365 jours glissants (l'année civile repartirait de zéro en janvier).
    var totalAnnee: String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        let debut = f.string(from: Calendar.current.date(byAdding: .day, value: -364, to: Date()) ?? Date())
        let n = m.jours.filter { $0.key >= debut }.values.reduce(0, +)
        let o = m.octetsJour.filter { $0.key >= debut }.values.reduce(0, +)
        return "\(pluriel(n, "supprimée")) · \(n == 0 ? "0 octet" : taille(o)) sur 365 jours"
    }

    func enTeteMois(_ cle: String) -> some View {
        HStack {
            Text(joli(cle)).font(.title3.bold())
            Spacer()
            Text("\(pluriel(m.bilan[cle]?["n"] ?? 0, "supprimée")) · \((m.bilan[cle]?["n"] ?? 0) == 0 ? "0 octet" : taille(m.bilan[cle]?["o"] ?? 0))")
                .font(.headline).monospacedDigit()
        }
        .padding(.top, 6)
    }

    func ligneJour(_ cle: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { ouvert = ouvert == cle ? nil : cle } label: {
                HStack {
                    Image(systemName: ouvert == cle ? "chevron.down" : "chevron.right")
                        .frame(width: 14).foregroundStyle(.secondary)
                    Text(jolieDate(cle)).font(.headline)
                    Spacer()
                    Text(chiffres(cle)).monospacedDigit().foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if ouvert == cle {
                if let detail = detail(cle) {
                    Text(detail).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                }
                let fichiers = Modele.miniaturesDuJour(cle)
                if !fichiers.isEmpty {
                    GrilleSupprimees(fichiers: fichiers)
                } else {
                    Text((m.jours[cle] ?? 0) == 0 ? "Rien supprimé ce jour-là."
                         : "Plus d'aperçu : ils sont effacés au bout de 30 jours.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Divider()
        }
    }

    var liste: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Bilan").font(.title.bold())
                Text(totalAnnee).font(.title3).monospacedDigit().foregroundStyle(.secondary)
                Spacer()
                Button(!m.rattrapage && m.nbASupprimer > 0 ? "Retrier (\(m.nbASupprimer) à supprimer)" : "Retrier") { m.retrier() }
                    .controlSize(.large)
            }
            if !m.message.isEmpty {
                Text(m.message).foregroundStyle(.secondary)
            }
            CalendrierView(jours: m.jours, resume: resume, manque: m.manque, rattraper: m.rattraper)
                .zIndex(1)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if m.jours.isEmpty {
                        Text("Aucun tri pour l'instant.").foregroundStyle(.secondary)
                    }
                    ForEach(mois, id: \.self) { moisCle in
                        enTeteMois(moisCle)
                        ForEach(m.jours.keys.filter { $0.hasPrefix(moisCle) }.sorted(by: >), id: \.self) { k in ligneJour(k) }
                    }
                }
            }
            Text("Les originaux restent 30 jours dans « Supprimés récemment ».")
                .font(.caption).foregroundStyle(.secondary)
        }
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
            case .tri: TriView(m: m)
            case .recap: RecapView(m: m)
            case .bilan: BilanView(m: m)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    func texte(_ t: String) -> some View {
        Text(t).font(.title3).multilineTextAlignment(.center).padding(40)
    }
}

final class Delegue: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }
}

@main
struct SouvenirsApp: App {
    @NSApplicationDelegateAdaptor(Delegue.self) private var delegue
    @StateObject private var m = Modele()

    var body: some Scene {
        WindowGroup("Ce jour-là") {
            Racine(m: m)
                .frame(minWidth: 820, minHeight: 720)
                .onAppear {
                    NSApp.activate(ignoringOtherApps: true)
                    m.demarrer()
                }
        }
    }
}
