import XCTest
@testable import OnwayUI

final class CarryCapacityDraftT577Tests: XCTestCase {
    func testDefaultDraftSelectsFirstModelOfDefaultVehicle() {
        let draft = CarryCapacityDraft()
        XCTAssertEqual(draft.vehicle, .van)
        XCTAssertEqual(draft.specificModel, CarrySpecificModel.models(for: .van).first)
        XCTAssertNil(draft.validate())
    }

    func testExplicitNilAlsoSelectsFirstModel() {
        let draft = CarryCapacityDraft(vehicle: .motorcycle, specificModel: nil)
        XCTAssertEqual(draft.specificModel, .motorcycleStandard)
        XCTAssertNil(draft.validate())
    }

    func testMismatchedModelNormalizesToVehicleFirstModel() {
        let draft = CarryCapacityDraft(vehicle: .car, specificModel: .vanStandard)
        XCTAssertEqual(draft.specificModel, .carSedan)
        XCTAssertNil(draft.validate())
    }

    func testSwitchingVehicleFollowsFirstModel() {
        var draft = CarryCapacityDraft()
        draft.selectVehicle(.motorcycle)
        XCTAssertEqual(draft.specificModel?.vehicleClass, .motorcycle)
        XCTAssertEqual(draft.specificModel, .motorcycleStandard)
        XCTAssertNotNil(draft.dimensions)
    }
}
