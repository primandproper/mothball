import UIKit
import UniformTypeIdentifiers
import XCTest

/// Walks the app through its App Store screenshots with made-up contacts. `make screenshots` runs
/// this and pulls the images out of the result bundle; `make test` leaves it out.
final class ScreenshotTests: XCTestCase {
  @MainActor
  func testScreenshots() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = [
      "-screenshotSeed", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()

    // Near the top, since rows below the fold don't exist until they're scrolled to.
    for name in ["Amy Softball Team", "Carla Subletter", "Dale Old Landlord"] {
      try tap(button(startingWith: name, in: app))
    }
    try snap("01-contacts")

    try tap(app.buttons["Review (3)"])
    XCTAssertTrue(app.buttons["Apply Changes"].waitForExistence(timeout: 10))
    try snap("02-review")

    try tap(app.buttons["Apply Changes"])
    try tap(app.buttons["Done"])
    try tap(app.tabBars.buttons["Mothballed"])
    XCTAssertTrue(app.navigationBars["Mothballed"].waitForExistence(timeout: 10))
    try snap("03-mothballed")

    try tap(button(startingWith: "Marcus Bell", in: app))
    XCTAssertTrue(app.navigationBars["Marcus Bell"].waitForExistence(timeout: 10))
    try snap("04-contact")
  }

  /// List rows read as one button labeled with everything in them.
  @MainActor
  private func button(startingWith label: String, in app: XCUIApplication) -> XCUIElement {
    app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
  }

  @MainActor
  private func tap(_ element: XCUIElement) throws {
    XCTAssertTrue(element.waitForExistence(timeout: 10), "no \(element)")
    element.tap()
  }

  @MainActor
  private func snap(_ name: String) throws {
    let attachment = XCTAttachment(
      uniformTypeIdentifier: UTType.png.identifier, name: "\(name).png",
      payload: try opaquePNG(XCUIScreen.main.screenshot().image), userInfo: nil)
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  /// The screenshot redrawn into a bitmap with no alpha channel, which App Store Connect requires.
  /// UIKit's own PNG encoding keeps the channel even for an opaque image.
  @MainActor
  private func opaquePNG(_ image: UIImage) throws -> Data {
    let cgImage = try XCTUnwrap(image.cgImage, "screenshot has no bitmap")
    let space = cgImage.colorSpace ?? CGColorSpaceCreateDeviceRGB()
    let context = try XCTUnwrap(
      CGContext(
        data: nil, width: cgImage.width, height: cgImage.height, bitsPerComponent: 8,
        bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
      "couldn't make an opaque bitmap")
    context.draw(cgImage, in: CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height))
    let flattened = try XCTUnwrap(context.makeImage(), "couldn't flatten the screenshot")

    let data = NSMutableData()
    let destination = try XCTUnwrap(
      CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil),
      "couldn't start a PNG")
    CGImageDestinationAddImage(destination, flattened, nil)
    return try XCTUnwrap(
      CGImageDestinationFinalize(destination) ? data as Data : nil, "couldn't write the PNG")
  }
}
