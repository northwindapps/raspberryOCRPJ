import Vision
import UIKit

class ImageProcessor: ObservableObject {
    @Published var recognizedText = ""
    @Published var blurScore: Float = 0.0
    @Published var isBlurred = false
    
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
}
