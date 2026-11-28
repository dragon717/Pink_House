import AppKit
import Foundation

// Run from the repository root: swift tools/wardrobe_storage/package_assets.swift
// ImageGen supplies the cutout alpha. This only slices the three cabinet frame pieces.
let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let source = root.appendingPathComponent("docs/design/wardrobe-storage")
let catalog = root.appendingPathComponent("ItemManager/Assets.xcassets/ThemeSkin/WardrobeStorage")
try FileManager.default.createDirectory(at: catalog, withIntermediateDirectories: true)
try Data("{\"info\":{\"author\":\"xcode\",\"version\":1},\"properties\":{\"provides-namespace\":false}}\n".utf8)
    .write(to: catalog.appendingPathComponent("Contents.json"))

func load(_ name: String) throws -> CGImage {
    let data = try Data(contentsOf: source.appendingPathComponent(name))
    guard let bitmap = NSBitmapImageRep(data: data), let image = bitmap.cgImage else {
        throw NSError(domain: "WardrobeStorageAssets", code: 1)
    }
    return image
}

func export(_ image: CGImage, rect: CGRect, name: String) throws {
    guard let crop = image.cropping(to: rect) else {
        throw NSError(domain: "WardrobeStorageAssets", code: 2)
    }
    let folder = catalog.appendingPathComponent("\(name).imageset")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let bitmap = NSBitmapImageRep(cgImage: crop)
    guard let png = bitmap.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "WardrobeStorageAssets", code: 3)
    }
    try png.write(to: folder.appendingPathComponent("\(name).png"))
    let contents: [String: Any] = [
        "images": [["filename": "\(name).png", "idiom": "universal"]],
        "info": ["author": "xcode", "version": 1]
    ]
    try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
        .write(to: folder.appendingPathComponent("Contents.json"))
    print("\(name): \(crop.width) × \(crop.height), alpha preserved")
}

let cabinet = try load("cabinet-source.png")
precondition(cabinet.width == 1024 && cabinet.height == 1536)
try export(cabinet, rect: CGRect(x: 122, y: 0, width: 780, height: 281), name: "storage_cabinet_crown")
try export(cabinet, rect: CGRect(x: 122, y: 511, width: 780, height: 253), name: "storage_cabinet_shelf")
try export(cabinet, rect: CGRect(x: 122, y: 1234, width: 780, height: 274), name: "storage_cabinet_base")
