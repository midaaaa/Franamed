//
//  CachedRemoteImage.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 12.10.2026.
//

import Combine
import SwiftUI

struct CachedRemoteImage: View {
    let url: URL?

    @State private var image: UIImage?

    init(url: URL?) {
        self.url = url
        _image = State(initialValue: url.flatMap(ImageCache.shared.image(for:)))
    }

    var body: some View {
        ZStack {
            Rectangle().fill(.fill.tertiary)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity)
            }
        }
        .task(id: url) { await load() }
        .onAppear(perform: reloadIfNeeded)
        .onReceive(NetworkAvailability.shared.didConnect.receive(on: DispatchQueue.main)) { _ in
            reloadIfNeeded()
        }
        .onReceive(ImageCache.shared.didStore.receive(on: DispatchQueue.main)) { storedURL in
            guard storedURL == url, image == nil, let cached = ImageCache.shared.image(for: storedURL) else { return }
            withAnimation(.easeOut(duration: 0.2)) { image = cached }
        }
    }

    private func reloadIfNeeded() {
        guard image == nil else { return }
        Task { await load() }
    }

    private func load() async {
        guard let url else {
            image = nil
            return
        }
        if let cached = ImageCache.shared.image(for: url) {
            image = cached
            return
        }
        image = nil
        guard let loaded = await ImageCache.shared.poster(for: url) else { return }
        withAnimation(.easeOut(duration: 0.2)) { image = loaded }
    }
}
