//
//  ContentView.swift
//  raspberryOCRPJ
//
//  Created by yano on 2026/04/05.
//

import SwiftUI

struct ContentView: View {
    @StateObject private var processor = ImageProcessor()
    @State private var currentImage: UIImage?
    let timer = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()
    
    var body: some View {
        VStack(spacing: 15) {
            // 画像表示エリア
            if let image = currentImage {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(height: 250)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(processor.isBlurred ? Color.red : Color.green, lineWidth: 4)
                    )
            } else {
                ProgressView().frame(height: 250)
            }
            
            // 品質スコア表示
            HStack {
                Text("Blur Score: \(String(format: "%.2f", processor.blurScore))")
                if processor.isBlurred {
                    Text("⚠️ BLURRED").foregroundColor(.red).bold()
                }
            }
            
            Divider()
            
            // OCR結果表示エリア
            ScrollView {
                Text(processor.recognizedText.isEmpty ? "(文字が見つかりません)" : processor.recognizedText)
                    .font(.system(.body, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
            .background(Color(.secondarySystemBackground))
            .cornerRadius(10)
        }
        .padding()
        .onReceive(timer) { _ in
            fetchImage()
        }
    }
    
    func fetchImage() {
        let url = URL(string: "http://raspberrypi.local:5000/api/capture?\(UUID().uuidString)")!
        URLSession.shared.dataTask(with: url) { data, _, _ in
            if let data = data, let image = UIImage(data: data) {
                DispatchQueue.main.async {
                    self.currentImage = image
                    self.processor.process(image: image)
                }
            }
        }
        .resume()
    }
}

