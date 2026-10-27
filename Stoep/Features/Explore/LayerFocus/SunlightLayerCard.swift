import CoreLocation
import SwiftUI

/// Entirely on-device: sun position and sunrise/sunset come from `SolarCalculator`, no backend needed.
struct SunlightLayerCard: View {
    let coordinate: CLLocationCoordinate2D
    let map: MapState

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var date = Date()
    @State private var hour = Self.currentHourFraction()
    @State private var showsDatePicker = false
    @State private var playTask: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Group {
                    if position.isAboveHorizon {
                        Text("Sun in the \(CompassDirection.name(for: position.azimuthDegrees)), \(Int(position.elevationDegrees.rounded()))° up")
                    } else {
                        Text("The sun is down")
                    }
                }
                .font(.stoep(.section))
                .foregroundStyle(.stoepInk)
                .accessibilityAddTraits(.isHeader)
                Text("Sunny side: \(CompassDirection.sunnySide(at: coordinate, on: date))")
                    .font(.stoep(.subheadline))
                    .foregroundStyle(.stoepInkSecondary)
            }

            HStack(spacing: 10) {
                dateChip
                Button(action: backToNow) {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.stoepAccentText)
                        .frame(width: 40, height: 40)
                        .background(.stoepTile, in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Back to now"))
                Spacer(minLength: 8)
                Text(sampleDate, format: .dateTime.hour().minute())
                    .font(.custom(Manrope.postScriptName(for: .bold), size: 28, relativeTo: .title).monospacedDigit())
                    .foregroundStyle(.stoepInk)
                    .contentTransition(.numericText())
            }

            SunTimeline(hour: $hour, daylight: daylightHours, timeLabel: { Text(sampleDate, format: .dateTime.hour().minute()) })
                .frame(height: 44)

            HStack(spacing: 12) {
                Button(action: togglePlay) {
                    Label(playTask == nil ? "Play" : "Pause", systemImage: playTask == nil ? "play.fill" : "pause.fill")
                        .font(.stoep(.subheadline, weight: .bold))
                        .foregroundStyle(.stoepAccentText)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 36)
                        .background(.stoepTile, in: .capsule)
                }
                .buttonStyle(.plain)
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 2) {
                    HStack(spacing: 10) {
                        if let sunrise = sunriseSunset.sunrise {
                            Label { Text(sunrise, format: .dateTime.hour().minute()) } icon: { Image(systemName: "sunrise") }
                        }
                        if let sunset = sunriseSunset.sunset {
                            Label { Text(sunset, format: .dateTime.hour().minute()) } icon: { Image(systemName: "sunset") }
                        }
                    }
                    if let daylight = daylightDuration {
                        Text("\(Int((daylight / 3600).rounded())) h of daylight")
                    }
                }
                .font(.stoep(.caption))
                .foregroundStyle(.stoepInkSecondary)
            }
        }
        .onAppear(perform: updateSunStudy)
        .onChange(of: sampleDate) { updateSunStudy() }
        .onDisappear {
            playTask?.cancel()
            map.sunStudy = nil
        }
    }

    private var dateChip: some View {
        Button {
            showsDatePicker = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "calendar")
                Text(date, format: .dateTime.day().month(.abbreviated))
                Image(systemName: "chevron.down")
                    .scaledSymbol(size: 11, weight: .bold, relativeTo: .caption)
            }
            .font(.stoep(.subheadline, weight: .bold))
            .foregroundStyle(.stoepInk)
            .padding(.horizontal, 14)
            .frame(minHeight: 40)
            .background(.stoepTile, in: .capsule)
        }
        .buttonStyle(.plain)
        .popover(isPresented: $showsDatePicker) {
            DatePicker("Date", selection: $date, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .padding()
                .frame(minWidth: 320)
                .presentationCompactAdaptation(.popover)
        }
    }

    // MARK: - Time

    private func updateSunStudy() {
        map.sunStudy = SunStudy(center: coordinate, date: sampleDate)
    }

    private func backToNow() {
        playTask?.cancel()
        playTask = nil
        date = Date()
        hour = Self.currentHourFraction()
    }

    /// Loops through the whole day and night from the current time until paused. Night runs three times faster
    /// than daylight, so most of the loop shows the sun. With Reduce Motion it steps an hour at a time.
    private func togglePlay() {
        if let playTask {
            playTask.cancel()
            self.playTask = nil
            return
        }
        let daylight = daylightHours
        playTask = Task {
            let pause: Duration = reduceMotion ? .milliseconds(700) : .milliseconds(50)
            var current = hour
            while !Task.isCancelled {
                let isDay = daylight?.contains(current) ?? true
                let step = reduceMotion ? 1.0 : (isDay ? 0.1 : 0.3)
                current = (current + step).truncatingRemainder(dividingBy: 24)
                hour = current
                try? await Task.sleep(for: pause)
            }
        }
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

    private var daylightDuration: TimeInterval? {
        guard let sunrise = sunriseSunset.sunrise, let sunset = sunriseSunset.sunset else { return nil }
        return sunset.timeIntervalSince(sunrise)
    }

    /// Sunrise to sunset as hours after local midnight, for the timeline.
    private var daylightHours: ClosedRange<Double>? {
        guard let sunrise = sunriseSunset.sunrise, let sunset = sunriseSunset.sunset else { return nil }
        let start = Calendar.current.startOfDay(for: date)
        let rise = sunrise.timeIntervalSince(start) / 3600, set = sunset.timeIntervalSince(start) / 3600
        return rise < set ? rise...set : nil
    }

    private static func currentHourFraction() -> Double {
        let components = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return Double(components.hour ?? 12) + Double(components.minute ?? 0) / 60
    }
}

/// 49 ticks, one every 30 minutes. Daylight ticks are darker; the current time is a wide accent tick and its
/// neighbours are taller. Drag to scrub; VoiceOver sees a real `Slider` with the time as its value.
struct SunTimeline: View {
    @Binding var hour: Double
    let daylight: ClosedRange<Double>?
    let timeLabel: () -> Text

    private static let tickCount = 49

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            Canvas { context, size in
                let spacing = size.width / CGFloat(Self.tickCount - 1)
                let current = Int((hour * 2).rounded())
                for index in 0..<Self.tickCount {
                    let tickHour = Double(index) / 2
                    let distance = abs(index - current)
                    let isCurrent = distance == 0
                    let height: CGFloat = isCurrent ? size.height : distance == 1 ? size.height * 0.7 : distance == 2 ? size.height * 0.55 : size.height * 0.4
                    let isDay = daylight?.contains(tickHour) ?? false
                    let lineWidth: CGFloat = isCurrent ? 3 : 1.5
                    let x = min(max(CGFloat(index) * spacing, lineWidth / 2), size.width - lineWidth / 2)
                    let rect = CGRect(x: x - lineWidth / 2, y: (size.height - height) / 2, width: lineWidth, height: height)
                    let color: Color = isCurrent ? .stoepAccent : .stoepInk.opacity(isDay ? 0.55 : 0.18)
                    context.fill(Path(roundedRect: rect, cornerRadius: lineWidth / 2), with: .color(color))
                }
            }
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { value in
                    let fraction = min(max(value.location.x / max(width, 1), 0), 1)
                    hour = (fraction * 48).rounded() / 2
                }
            )
        }
        .accessibilityRepresentation {
            Slider(value: $hour, in: 0...24, step: 0.5) {
                Text("Time of day")
            }
            .accessibilityValue(timeLabel())
        }
    }
}
