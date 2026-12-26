import CoreGraphics
import Foundation

let output = URL(fileURLWithPath: CommandLine.arguments[1])
let options = [kCGPDFContextUserPassword as String: "fixture",
               kCGPDFContextOwnerPassword as String: "fixture-owner"]
let pdf = CGContext(output as CFURL, mediaBox: nil, options as CFDictionary)!
pdf.beginPDFPage(nil)
pdf.fill(CGRect(x: 0, y: 0, width: 10, height: 10))
pdf.endPDFPage()
pdf.closePDF()
