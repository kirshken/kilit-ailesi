import XCTest
@testable import KilitCore

final class MagneticNorthSolverTests: XCTestCase {
    /// Telefonun duruşu: saat yönünde `yaw`, sonra kendi x ekseninde `pitch` kadar eğik. Satırlar telefonun eksenleri.
    private func rotation(yaw: Double, pitch: Double) -> [[Double]] {
        let a = -yaw * .pi / 180, p = pitch * .pi / 180
        let y = [cos(a), sin(a), 0.0], x = [sin(a), -cos(a), 0.0], z = [0.0, 0.0, 1.0]
        func mix(_ u: [Double], _ v: [Double], _ s: Double, _ t: Double) -> [Double] { (0..<3).map { u[$0] * s + v[$0] * t } }
        return [x, mix(y, z, cos(p), sin(p)), mix(z, y, cos(p), -sin(p))]
    }

    /// Kuzeyi çerçevede `northYaw` yönünde olan Türkiye alanı: yatay 25, aşağı 40 µT.
    private func run(yaws: [Double], northYaw: Double, phone: [Double], pitch: (Int) -> Double,
                     noise: Double = 0) -> MagneticNorthSolver.Solution? {
        var solver = MagneticNorthSolver()
        let n = -northYaw * .pi / 180
        let world: [Double] = [25 * cos(n), 25 * sin(n), -40]
        for (i, yaw) in yaws.enumerated() {
            let r = rotation(yaw: yaw, pitch: pitch(i))
            // Linux derleyicisi tek satırlık ifadede tür çıkarımında zaman aşımına uğruyor; adımlara bölündü.
            let field: [Double] = (0..<3).map { (axis: Int) -> Double in
                var sum: Double = phone[axis]
                for k in 0..<3 { sum += r[axis][k] * world[k] }
                let wobble: Double = noise * sin(Double(i * 7 + axis * 13))
                return sum + wobble
            }
            solver.add(rotation: r, field: field)
        }
        return solver.solve()
    }

    func testFindsNorthDespiteStrongPhoneMagnetism() throws {
        // Dünyanın yatay alanından kat kat güçlü telefon alanı; bir tur, telefon düz.
        for north in [0.0, 73, 210, 355] {
            let s = try XCTUnwrap(run(yaws: Array(stride(from: 0.0, to: 360, by: 5)), northYaw: north,
                                      phone: [180, -95, 300], pitch: { _ in 8 }, noise: 0.5))
            XCTAssertEqual(Qibla.turn(heading: s.northYaw, bearing: north), 0, accuracy: 1)
            XCTAssertEqual(s.horizontal, 25, accuracy: 0.6)
            XCTAssertGreaterThan(s.coverage, 0.9)
        }
    }

    func testHalfTurnWithTiltingIsEnough() throws {
        let s = try XCTUnwrap(run(yaws: Array(stride(from: 20.0, to: 200, by: 4)), northYaw: 140,
                                  phone: [-60, 40, 15], pitch: { 25 * sin(Double($0) / 5) }, noise: 0.5))
        XCTAssertEqual(Qibla.turn(heading: s.northYaw, bearing: 140), 0, accuracy: 2)
        XCTAssertGreaterThan(s.coverage, 0.3)
    }

    func testStandingStillGivesNoAnswer() {
        XCTAssertNil(run(yaws: Array(repeating: 40, count: 100), northYaw: 0, phone: [0, 0, 0], pitch: { _ in 0 }))
    }
}
