//
//  AILordsMenuView.swift
//  Feudalism
//
//  Glavni izbornik AI lordova: lista → detalj (amblem, 3D, 3 jezika modela).
//

import SceneKit
import SwiftUI

struct AILordsMenuView: View {
    @EnvironmentObject private var gameState: GameState
    @ObservedObject private var profileStore = AILordProfileStore.shared
    @Binding var isPresented: Bool
    @State private var selectedLordId: String?

    var body: some View {
        VStack(spacing: 16) {
            if let selectedLordId, let profile = profileStore.profile(id: selectedLordId) {
                lordDetail(profile)
            } else {
                lordList
            }
        }
    }

    // MARK: - Lista

    private var lordList: some View {
        VStack(spacing: 16) {
            menuBackHeader(titleKey: "menu_ai_lords", language: gameState.appLanguage) {
                isPresented = false
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    sectionTitle("Lordovi")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 12)], spacing: 12) {
                        ForEach(profileStore.realmLordProfiles) { profile in
                            lordCard(profile)
                        }
                    }
                    sectionTitle("Akademija")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 12)], spacing: 12) {
                        ForEach(profileStore.academyProfiles) { profile in
                            lordCard(profile)
                        }
                    }
                    sectionTitle("Sustav")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 12)], spacing: 12) {
                        ForEach(profileStore.systemProfiles) { profile in
                            lordCard(profile)
                        }
                    }
                }
                .padding(.horizontal, 4)
                .padding(.bottom, 8)
            }
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.custom("Georgia", size: 16))
            .foregroundStyle(.white.opacity(0.9))
    }

    private func lordCard(_ profile: AILordProfile) -> some View {
        let language = gameState.appLanguage
        return Button {
            selectedLordId = profile.id
        } label: {
            HStack(alignment: .center, spacing: 12) {
                emblemBadge(profile, size: 40)
                VStack(alignment: .leading, spacing: 4) {
                    Text(profile.localizedName(language: language))
                        .font(.custom("Georgia", size: 18))
                        .foregroundStyle(.white.opacity(0.95))
                    Text(styleLine(profile, language: language))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))
                    Text("Jezik \(profile.activeVersionLabel)")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.yellow.opacity(0.85))
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.35))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Detalj

    private func lordDetail(_ profile: AILordProfile) -> some View {
        let language = gameState.appLanguage
        return VStack(spacing: 14) {
            HStack(spacing: 10) {
                Button {
                    selectedLordId = nil
                } label: {
                    Label("Natrag", systemImage: "chevron.backward")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.1), in: Capsule())
                }
                .buttonStyle(.plain)
                Spacer()
                Text(profile.localizedName(language: language))
                    .font(.custom("Georgia", size: 22))
                    .foregroundStyle(.white.opacity(0.98))
                Spacer()
                Color.clear.frame(width: 88, height: 1)
            }

            HStack(alignment: .top, spacing: 18) {
                VStack(spacing: 10) {
                    emblemBadge(profile, size: 72)
                    Text("Amblem")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .frame(width: 100)

                LordModelPreview(colorHex: profile.displayColorHex, iconName: profile.displayIconName)
                    .frame(maxWidth: .infinity)
                    .frame(height: 220)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                    )

                VStack(alignment: .leading, spacing: 8) {
                    Text(profile.localizedDescription(language: language))
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.72))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(styleLine(profile, language: language))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))
                    Text("Aktivan jezik \(profile.activeVersionLabel)")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.yellow.opacity(0.9))
                }
                .frame(width: 200, alignment: .leading)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    AILordDNARadarSection(
                        profile: profile,
                        levelValue: profileStore.level(for: profile).value,
                        weights: profileStore.weights(for: profile)
                    )

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Jezici modela")
                            .font(.custom("Georgia", size: 16))
                            .foregroundStyle(.white.opacity(0.95))
                        Text("Temelj 1.0 se ne mijenja. Trening kopira aktivni jezik u slobodno mjesto (1.5, 2.0…).")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.5))
                        HStack(spacing: 10) {
                            ForEach(Array(profile.modelSlots.enumerated()), id: \.element.id) { index, slot in
                                modelSlotCard(profile: profile, index: index, slot: slot)
                            }
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
        }
    }

    private func modelSlotCard(profile: AILordProfile, index: Int, slot: AILordModelSlot) -> some View {
        let active = profile.activeSlotIndex == index
        let enabled = slot.isSelectable
        return Button {
            guard enabled else { return }
            profileStore.selectModelSlot(profileId: profile.id, index: index)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Jezik \(index + 1)")
                        .font(.system(size: 12, weight: .semibold))
                    Spacer()
                    if active {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.yellow)
                    }
                }
                Text(slot.kindTitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.55))
                Text(slot.versionLabel)
                    .font(.system(size: 22, weight: .bold, design: .monospaced))
                    .foregroundStyle(enabled ? .white.opacity(0.95) : .white.opacity(0.3))
                if slot.isFoundation {
                    Text("trajno · ne dira se")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.4))
                } else if slot.isEmpty {
                    Text("slobodno mjesto")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.4))
                } else if let parent = slot.parentSlotId {
                    Text("iz \(shortParent(parent))")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.4))
                        .lineLimit(1)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 110, alignment: .topLeading)
            .background(
                active ? Color.yellow.opacity(0.18) : Color.white.opacity(enabled ? 0.08 : 0.04),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(active ? Color.yellow.opacity(0.7) : Color.white.opacity(0.1), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private func shortParent(_ id: String) -> String {
        if id.hasSuffix(".jezik.0") { return "1.0" }
        if id.hasSuffix(".jezik.1") { return "jezik 2" }
        if id.hasSuffix(".jezik.2") { return "jezik 3" }
        return "roditelj"
    }

    private func emblemBadge(_ profile: AILordProfile, size: CGFloat) -> some View {
        let color = Color(hex: profile.displayColorHex) ?? .gray
        return ZStack {
            Circle()
                .fill(color.opacity(0.25))
            Circle()
                .strokeBorder(color.opacity(0.85), lineWidth: 2)
            Image(systemName: profile.displayIconName)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(color)
        }
        .frame(width: size, height: size)
    }

    private func styleLine(_ profile: AILordProfile, language: AppLanguage) -> String {
        let style = LocalizedStrings.string(for: profile.fightingStyle.localizationKey, language: language)
        let focus = LocalizedStrings.string(for: profile.strategyFocus.localizationKey, language: language)
        return "\(style) · \(focus)"
    }
}

// MARK: - Jednostavan 3D pregled (mjesto za pravi model)

private struct LordModelPreview: NSViewRepresentable {
    let colorHex: String
    let iconName: String

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = NSColor(calibratedWhite: 0.08, alpha: 1)
        view.allowsCameraControl = true
        view.autoenablesDefaultLighting = true
        view.scene = makeScene()
        return view
    }

    func updateNSView(_ nsView: SCNView, context: Context) {
        nsView.scene = makeScene()
    }

    private func makeScene() -> SCNScene {
        let scene = SCNScene()
        let color = NSColor(Color(hex: colorHex) ?? .gray)

        let body = SCNCylinder(radius: 0.35, height: 1.1)
        body.firstMaterial?.diffuse.contents = color
        let bodyNode = SCNNode(geometry: body)
        bodyNode.position = SCNVector3(0, 0.55, 0)

        let head = SCNSphere(radius: 0.28)
        head.firstMaterial?.diffuse.contents = color.blended(withFraction: 0.25, of: .white) ?? color
        let headNode = SCNNode(geometry: head)
        headNode.position = SCNVector3(0, 1.35, 0)

        let base = SCNCylinder(radius: 0.55, height: 0.08)
        base.firstMaterial?.diffuse.contents = NSColor(calibratedWhite: 0.2, alpha: 1)
        let baseNode = SCNNode(geometry: base)
        baseNode.position = SCNVector3(0, 0.04, 0)

        let root = SCNNode()
        root.addChildNode(baseNode)
        root.addChildNode(bodyNode)
        root.addChildNode(headNode)
        scene.rootNode.addChildNode(root)

        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.position = SCNVector3(0, 1.2, 3.2)
        camera.look(at: SCNVector3(0, 0.8, 0))
        scene.rootNode.addChildNode(camera)

        let light = SCNNode()
        light.light = SCNLight()
        light.light?.type = .omni
        light.position = SCNVector3(2, 3, 4)
        scene.rootNode.addChildNode(light)

        return scene
    }
}
