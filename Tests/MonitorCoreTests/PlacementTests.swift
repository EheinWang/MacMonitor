import CoreGraphics
import Foundation
import Testing
@testable import MonitorCore

@Test func allowsEitherSideButAvoidsCameraAndOffscreenItems() {
    let screen = CGRect(x: 0, y: 0, width: 1470, height: 956)
    let left = CGRect(x: 0, y: 924, width: 645.5, height: 32)
    let right = CGRect(x: 824.5, y: 924, width: 645.5, height: 32)
    func fits(_ x: CGFloat, y: CGFloat = 923) -> Bool {
        fitsMenuBar(CGRect(x:x, y:y, width:376, height:33), screen:screen, left:left, right:right)
    }
    #expect(fits(211))
    #expect(fits(930))
    #expect(!fits(540))
    #expect(!fits(0, y:-33))
    #expect(!fits(1200))
    #expect(fitsMenuBar(CGRect(x:540,y:923,width:376,height:33),screen:screen,left:nil,right:nil))
}
