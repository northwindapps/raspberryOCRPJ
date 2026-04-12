import Vision
import UIKit
import Foundation

class ImageProcessor: ObservableObject {
    @Published var recognizedText = ""
    @Published var blurScore: Float = 0.0
    @Published var isBlurred = false
    @Published var gemmaResponse = ""
    @Published var isProcessingGemma = false
    @Published var gemmaError: String? = nil
    
    private let openRouterApiKey: String = {
        if let path = Bundle.main.path(forResource: "Config", ofType: "plist"),
           let dict = NSDictionary(contentsOfFile: path) as? [String: Any],
           let key = dict["OPENROUTER_API_KEY"] as? String {
            return key
        }
        return ""
    }()
    
    func process(image: UIImage) {
        guard let cgImage = image.cgImage else { return }
        
        let ocrRequest = VNRecognizeTextRequest { [weak self] request, _ in
            guard let observations = request.results as? [VNRecognizedTextObservation] else { return }
            
            let text = observations
                .compactMap { $0.topCandidates(1).first?.string }
                .joined(separator: "\n")
            
            // 👉 compute confidence (used as blur proxy)
            let confidences = observations.compactMap {
                $0.topCandidates(1).first?.confidence
            }
            let avgConfidence = confidences.isEmpty
                ? 0
                : confidences.reduce(0, +) / Float(confidences.count)
            
            DispatchQueue.main.async {
                self?.recognizedText = text
                self?.blurScore = avgConfidence
                self?.isBlurred = avgConfidence < 0.5
                
                // Send to Gemma via OpenRouter
                Task {
                    await self?.callGemma(with: text)
                }
            }
        }
        
        ocrRequest.recognitionLevel = .accurate
        
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try handler.perform([ocrRequest])
            } catch {
                print("Vision error:", error)
            }
        }
    }
    
    private func callGemma(with text: String) async {
        guard !openRouterApiKey.isEmpty else {
            self.gemmaError = "OpenRouter API key not configured"
            return
        }
        
        DispatchQueue.main.async {
            self.isProcessingGemma = true
            self.gemmaError = nil
        }
        
        do {
            let result = try await sendToGemmaViaOpenRouter(text)
            DispatchQueue.main.async {
                self.gemmaResponse = result
                self.isProcessingGemma = false
            }
        } catch {
            DispatchQueue.main.async {
                self.gemmaError = error.localizedDescription
                self.isProcessingGemma = false
            }
        }
    }
    
    private func sendToGemmaViaOpenRouter(_ ocrText: String) async throws -> String {
        let url = URL(string: "https://openrouter.ai/api/v1/chat/completions")!
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(openRouterApiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let payload: [String: Any] = [
            "model": "google/gemma-2-9b-it",
            "messages": [
                [
                    "role": "user",
                    "content": "Process this OCR text and extract key information:\n\n\(ocrText)"
                ]
            ],
            "max_tokens": 500
        ]
        
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw NSError(domain: "Invalid response", code: -1)
        }
        
        guard (200...299).contains(httpResponse.statusCode) else {
            throw NSError(domain: "HTTP Error \(httpResponse.statusCode)", code: httpResponse.statusCode)
        }
        
        let decodedResponse = try JSONDecoder().decode(OpenRouterResponse.self, from: data)
        return decodedResponse.choices.first?.message.content ?? "No response from Gemma"
    }
}

struct OpenRouterResponse: Codable {
    struct Choice: Codable {
        struct Message: Codable {
            let content: String
        }
        let message: Message
    }
    let choices: [Choice]
}
