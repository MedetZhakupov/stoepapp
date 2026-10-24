import CoreLocation
import SwiftUI

/// Entirely on-device: sun position and sunrise/sunset come from `SolarCalculator`, no backend needed.
struct SunlightLayerCard: View {
    let coordinate: CLLocationCoordinate2D
    let map: MapState

    @State private var date = Date()
    @State private var hour = Self.currentHourFraction()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(position.isAboveHorizon ? "The sun is up" : "The sun is down")
                    .font(.stoep(.headline))
                Text("Sunny side: \(sunnySide)")
                    .font(.stoep(.footnote))
                    .foregroundStyle(.secondary)
            }

            SunPathDiagram(position: position)
                .frame(height: 70)

            Slider(value: $hour, in: 0...24, step: 0.25)
                .tint(.orange)
                .accessibilityLabel(Text("Time of day"))
                .accessibilityValue(Text(sampleDate.formatted(date: .omitted, time: .shortened)))

            HStack {
                if let sunrise = sunriseSunset.sunrise {
                    Label(sunrise.formatted(date: .omitted, time: .shortened), systemImage: "sunrise")
                }
                Spacer()
                Text(sampleDate.formatted(date: .omitted, time: .shortened))
                    .font(.stoep(.value))
                    .foregroundStyle(.primary)
                Spacer()
                if let sunset = sunriseSunset.sunset {
                    Label(sunset.formatted(date: .omitted, time: .shortened), systemImage: "sunset")
                }
            }
            .font(.stoep(.caption))
            .foregroundStyle(.secondary)
        }
        .onAppear {
            // Close, pitched view so the shadows and the sun path around the building read in 3D.
            map.move(to: MapCamera(center: coordinate, zoom: 17, pitch: 60, bearing: 20))
            updateSunStudy()
        }
        .onChange(of: sampleDate) { updateSunStudy() }
        .onDisappear { map.sunStudy = nil }
    }

    private func updateSunStudy() {
        map.sunStudy = SunStudy(center: coordinate, date: sampleDate)
    }

    private var sampleDate: Date {
        Calendar.current.startOfDay(for: date).addingTimeInterval(hour * 3600)
    }

    private var position: SolarPosition {
        SolarCalculator.position(at: sampleDate, coordinate: coordinate)
    }

    private var sunriseSunset: (sunrise: Date?, sunset: Date?) {
        SolarCalculator.sunriseSunset(on: date, coordinate: coordinate)
    }

    /// Cardinal direction the sun is in at local solar noon — a simple stand-in for real shadow analysis,
    /// which would need the building's footprint and orientation.
    private var sunnySide: String {
        let noon = Calendar.current.startOfDay(for: date).addingTimeInterval(12 * 3600)
        let noonPosition = SolarCalculator.position(at: noon, coordinate: coordinate)
        return Self.compassDirection(for: noonPosition.azimuthDegrees)
    }

    private static func compassDirection(for azimuth: Double) -> String {
        let names = [
            String(localized: "north"), String(localized: "north-east"), String(localized: "east"), String(localized: "south-east"),
            String(localized: "south"), String(localized: "south-west"), String(localized: "west"), String(localized: "north-west"),
        ]
        let index = Int((azimuth / 45).rounded()) % 8
        return names[index]
    }

    private static func currentHourFraction() -> Double {
        let components = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return Double(components.hour ?? 12) + Double(components.minute ?? 0) / 60
    }
}

/// A simplified sun-path illustration: the dot moves left to right across the day and higher at midday,
/// driven by the sun's azimuth and elevation. Illustrative, not a literal sky projection.
struct SunPathDiagram: View {
    let position: SolarPosition

    var body: some View {
        Canvas { context, size in
            var arc = Path()
            arc.addArc(
                center: CGPoint(x: size.width / 2, y: size.height),
                radius: size.width / 2,
                startAngle: .degrees(180),
                endAngle: .degrees(0),
                clockwise: false
            )
            context.stroke(arc, with: .color(.orange.opacity(0.3)), style: StrokeStyle(lineWidth: 2, dash: [4, 4]))

            var horizon = Path()
            horizon.move(to: CGPoint(x: 0, y: size.height))
            horizon.addLine(to: CGPoint(x: size.width, y: size.height))
            context.stroke(horizon, with: .color(.secondary.opacity(0.3)), lineWidth: 1)

            let clampedAzimuth = min(max(position.azimuthDegrees, 45), 315)
            let xFraction = (clampedAzimuth - 45) / 270
            let elevationFraction = max(0, min(1, position.elevationDegrees / 90))
            let point = CGPoint(x: xFraction * size.width, y: size.height - elevationFraction * size.height)

            let sunColor: Color = position.isAboveHorizon ? .orange : .secondary
            context.fill(Path(ellipseIn: CGRect(x: point.x - 6, y: point.y - 6, width: 12, height: 12)), with: .color(sunColor))
        }
        .accessibilityHidden(true)
    }
}
