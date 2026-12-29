import SwiftUI
import MapKit
import UIKit
import KilitCore
import KilitDesign

/// Kıble sekmesi: haritada bulunduğunuz yerden Kâbe'ye çizgi ve yön açısı.
struct QiblaView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.kilitTheme) private var theme

    var body: some View {
        let loc = model.location
        let bearing = Qibla.bearing(latitude: loc.latitude, longitude: loc.longitude)
        let distance = Qibla.distanceKm(latitude: loc.latitude, longitude: loc.longitude)
        ZStack(alignment: .bottom) {
            QiblaMap(latitude: loc.latitude, longitude: loc.longitude, lineColor: UIColor(theme.accent))
                .ignoresSafeArea(edges: .top)

            HStack(spacing: Spacing.m) {
                ZStack {
                    Circle().fill(theme.accentSoft)
                    Image(systemName: "location.north.fill")
                        .font(.title3)
                        .foregroundStyle(theme.accent)
                        .rotationEffect(.degrees(bearing))
                }
                .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Kâbe yönü kuzeyden \(Int(bearing.rounded()))°")
                        .font(.headline)
                    Text("\(loc.name) · yaklaşık \(Int((distance / 10).rounded() * 10).formatted()) km")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(Spacing.m)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Spacing.radius, style: .continuous))
            .padding(Spacing.m)
        }
    }
}

/// MapKit haritası: konum, Kâbe ve aralarındaki büyük daire çizgisi.
struct QiblaMap: UIViewRepresentable {
    let latitude: Double
    let longitude: Double
    let lineColor: UIColor

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.mapType = .hybrid
        map.pointOfInterestFilter = .excludingAll
        map.showsCompass = true
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        context.coordinator.lineColor = lineColor
        map.removeOverlays(map.overlays)
        map.removeAnnotations(map.annotations)

        let here = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        let kaaba = CLLocationCoordinate2D(latitude: Qibla.kaabaLatitude, longitude: Qibla.kaabaLongitude)
        var coords = [here, kaaba]
        let line = MKGeodesicPolyline(coordinates: &coords, count: 2)
        map.addOverlay(line)

        let me = MKPointAnnotation()
        me.coordinate = here
        me.title = "Konumunuz"
        let k = MKPointAnnotation()
        k.coordinate = kaaba
        k.title = "Kâbe"
        map.addAnnotations([me, k])

        let rect = line.boundingMapRect
        map.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 90, left: 50, bottom: 160, right: 50), animated: false)
    }

    func makeCoordinator() -> Coordinator { Coordinator(lineColor: lineColor) }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var lineColor: UIColor
        init(lineColor: UIColor) { self.lineColor = lineColor }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            let r = MKPolylineRenderer(overlay: overlay)
            r.strokeColor = lineColor
            r.lineWidth = 4
            r.lineCap = .round
            return r
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            let view = MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: "pin")
            if (annotation.title ?? nil) == "Kâbe" {
                view.glyphImage = UIImage(systemName: "cube.fill")
                view.markerTintColor = .black
            } else {
                view.glyphImage = UIImage(systemName: "person.fill")
                view.markerTintColor = lineColor
            }
            view.titleVisibility = .visible
            return view
        }
    }
}
