import CoreGraphics

@main
struct FacePairingChecks {

    /*
     MARK: - Checks
     */

    static func main() {
        let person = CGRect(x: 0.21, y: 0.24, width: 0.12, height: 0.12)
        let other = CGRect(x: 0.76, y: 0.48, width: 0.1, height: 0.1)
        let first = [person, other]
        let shifted = person.offsetBy(dx: -0.04, dy: 0.025)
        let second = [other.offsetBy(dx: 0.005, dy: -0.01), shifted]

        let matched = FacePairing.getPairs(first, second)
        precondition(matched == [.init(first: 0, second: 1), .init(first: 1, second: 0)])
        precondition(FacePairing.getPairs(first, [shifted]) == [.init(first: 0, second: 0)])
        precondition(FacePairing.getPairs([person], [other]).isEmpty)
        precondition(FacePairing.getPairs(first, []).isEmpty)
        precondition(FacePairing.getPairs([person], [shifted, shifted.offsetBy(dx: -0.001, dy: 0)]).isEmpty)
        precondition(FacePairing.getPairs([person], [person.insetBy(dx: 0.05, dy: 0.05)]).isEmpty)
        print("Face pairing checks passed")
    }
}
