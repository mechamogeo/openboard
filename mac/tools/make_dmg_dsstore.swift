import Foundation

@main
struct MakeDMGDSStore {
    struct Record {
        let filename: String
        let code: String
        let type: String
        let payload: Data
    }

    static func main() throws {
        let args = Array(CommandLine.arguments.dropFirst())
        guard args.count == 13 || args.count == 16 else {
            fail("usage: make_dmg_dsstore <mount-dir> <bg-rel-path> <app-name> <win-x> <win-y> <win-w> <win-h> <icon-size> <text-size> <app-x> <app-y> <apps-x> <apps-y> [bg-r bg-g bg-b]")
        }

        let mountDir = args[0]
        let bgRelPath = args[1]
        let appName = args[2]
        let winX = parseInt(args[3], "win-x")
        let winY = parseInt(args[4], "win-y")
        let winW = parseInt(args[5], "win-w")
        let winH = parseInt(args[6], "win-h")
        let iconSize = parseDouble(args[7], "icon-size")
        let textSize = parseDouble(args[8], "text-size")
        let appX = parseUInt32(args[9], "app-x")
        let appY = parseUInt32(args[10], "app-y")
        let appsX = parseUInt32(args[11], "apps-x")
        let appsY = parseUInt32(args[12], "apps-y")
        let bgR = args.count == 16 ? parseDouble(args[13], "bg-r") : 1.0
        let bgG = args.count == 16 ? parseDouble(args[14], "bg-g") : 1.0
        let bgB = args.count == 16 ? parseDouble(args[15], "bg-b") : 1.0

        let bgURL = URL(fileURLWithPath: mountDir).appendingPathComponent(bgRelPath)
        guard FileManager.default.fileExists(atPath: bgURL.path) else {
            fail("background file not found at \(bgURL.path)")
        }

        let bookmark = try bgURL.bookmarkData(
            options: [.suitableForBookmarkFile],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )

        let bwspDict: [String: Any] = [
            "ContainerShowSidebar": false,
            "ShowPathbar": false,
            "ShowSidebar": false,
            "ShowStatusBar": false,
            "ShowTabView": false,
            "ShowToolbar": false,
            "SidebarWidthTenElevenOrLater": 147.0,
            "WindowBounds": "{{\(winX), \(winY)}, {\(winW), \(winH)}}",
        ]
        let bwspData = try PropertyListSerialization.data(fromPropertyList: bwspDict, format: .binary, options: 0)

        var icvpDict: [String: Any] = [
            "arrangeBy": "none",
            "backgroundColorBlue": bgB,
            "backgroundColorGreen": bgG,
            "backgroundColorRed": bgR,
            "backgroundType": 2,
            "gridOffsetX": 0.0,
            "gridOffsetY": 0.0,
            "gridSpacing": 100.0,
            "iconSize": iconSize,
            "labelOnBottom": true,
            "showIconPreview": true,
            "showItemInfo": false,
            "textSize": textSize,
            "viewOptionsVersion": 1,
        ]
        if let aliasData = makeClassicAlias(mountDir: mountDir, relPath: bgRelPath) {
            icvpDict["backgroundImageAlias"] = aliasData
        }
        let icvpData = try PropertyListSerialization.data(fromPropertyList: icvpDict, format: .binary, options: 0)

        let records = [
            Record(filename: ".", code: "bwsp", type: "blob", payload: bwspData),
            Record(filename: ".", code: "icvp", type: "blob", payload: icvpData),
            Record(filename: ".", code: "pBBk", type: "blob", payload: bookmark),
            Record(filename: ".", code: "vSrn", type: "long", payload: bigEndian(UInt32(1))),
            Record(filename: ".", code: "vstl", type: "type", payload: Data("icnv".utf8)),
            Record(filename: appName, code: "Iloc", type: "blob", payload: iconLocation(x: appX, y: appY)),
            Record(filename: "Applications", code: "Iloc", type: "blob", payload: iconLocation(x: appsX, y: appsY)),
        ].sorted { lhs, rhs in
            let lName = lhs.filename.lowercased()
            let rName = rhs.filename.lowercased()
            if lName != rName { return lName < rName }
            return lhs.code < rhs.code
        }

        let dsStoreData = try buildDSStore(records: records)
        let outURL = URL(fileURLWithPath: mountDir).appendingPathComponent(".DS_Store")
        try dsStoreData.write(to: outURL, options: .atomic)
    }

    static func iconLocation(x: UInt32, y: UInt32) -> Data {
        var data = Data()
        data.append(bigEndian(x))
        data.append(bigEndian(y))
        data.append(contentsOf: [0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x00, 0x00])
        return data
    }

    static func makeClassicAlias(mountDir: String, relPath: String) -> Data? {
        let volURL = URL(fileURLWithPath: mountDir)
        let volName = (try? volURL.resourceValues(forKeys: [.volumeNameKey]).volumeName) ?? volURL.lastPathComponent
        let fileURL = volURL.appendingPathComponent(relPath)
        let parentURL = fileURL.deletingLastPathComponent()
        let fileName = fileURL.lastPathComponent
        let parentName = parentURL.lastPathComponent

        let fileAttrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path)
        let parentAttrs = try? FileManager.default.attributesOfItem(atPath: parentURL.path)
        let fileInode = (fileAttrs?[.systemFileNumber] as? NSNumber)?.uint32Value ?? 0
        let parentInode = (parentAttrs?[.systemFileNumber] as? NSNumber)?.uint32Value ?? 0

        let macEpoch: TimeInterval = -2_082_844_800
        let creationDate = (fileAttrs?[.creationDate] as? Date) ?? Date()
        let macTime = UInt32(max(0, Int64(creationDate.timeIntervalSince1970 - macEpoch)))

        var body = Data()
        body.append(pascalString(volName, fieldLength: 28))
        body.append(bigEndian(macTime))
        body.append(Data("H+".utf8))
        body.append(bigEndian(UInt16(5)))
        body.append(bigEndian(parentInode))
        body.append(pascalString(fileName, fieldLength: 64))
        body.append(bigEndian(fileInode))
        body.append(bigEndian(macTime))
        body.append(Data(count: 8))
        body.append(bigEndian(UInt16(0xFFFF)))
        body.append(bigEndian(UInt16(0xFFFF)))
        body.append(bigEndian(UInt32(0x00000D02)))
        body.append(bigEndian(UInt16(0)))
        body.append(Data(count: 10))

        func appendTag(_ tag: UInt16, _ payload: Data) {
            body.append(bigEndian(tag))
            body.append(bigEndian(UInt16(payload.count)))
            body.append(payload)
            if payload.count % 2 == 1 { body.append(0) }
        }
        appendTag(0, Data(parentName.utf8))
        appendTag(1, bigEndian(parentInode))
        let hfsPath = "\(volName):\(relPath.replacingOccurrences(of: "/", with: ":"))"
        appendTag(2, Data(hfsPath.utf8))
        appendTag(14, utf16BEWithCount16(fileName))
        appendTag(15, utf16BEWithCount16(volName))
        let posixRel = relPath.hasPrefix("/") ? relPath : "/\(relPath)"
        appendTag(18, Data(posixRel.utf8))
        appendTag(19, Data(mountDir.utf8))
        body.append(bigEndian(UInt16(0xFFFF)))
        body.append(bigEndian(UInt16(0)))

        let totalSize = 10 + body.count
        guard totalSize <= Int(UInt16.max) else { return nil }
        var alias = Data()
        alias.append(Data(count: 4))
        alias.append(bigEndian(UInt16(totalSize)))
        alias.append(bigEndian(UInt16(2)))
        alias.append(bigEndian(UInt16(0)))
        alias.append(body)
        return alias
    }

    static func pascalString(_ s: String, fieldLength: Int) -> Data {
        let bytes = Array(s.utf8.prefix(fieldLength - 1))
        var out = Data()
        out.append(UInt8(bytes.count))
        out.append(contentsOf: bytes)
        if out.count < fieldLength {
            out.append(Data(count: fieldLength - out.count))
        }
        return out
    }

    static func utf16BEWithCount16(_ s: String) -> Data {
        let units = Array(s.utf16)
        var out = Data()
        out.append(bigEndian(UInt16(units.count)))
        for u in units { out.append(bigEndian(u)) }
        return out
    }

    static func buildDSStore(records: [Record]) throws -> Data {
        var leaf = Data()
        leaf.append(bigEndian(UInt32(0)))
        leaf.append(bigEndian(UInt32(records.count)))
        for rec in records {
            let units = Array(rec.filename.utf16)
            leaf.append(bigEndian(UInt32(units.count)))
            for u in units { leaf.append(bigEndian(u)) }
            leaf.append(Data(rec.code.utf8.prefix(4)))
            leaf.append(Data(rec.type.utf8.prefix(4)))
            if rec.type == "blob" {
                leaf.append(bigEndian(UInt32(rec.payload.count)))
            }
            leaf.append(rec.payload)
        }

        var leafOrder: UInt32 = 12
        while (1 << leafOrder) < leaf.count {
            leafOrder += 1
        }
        let leafSize = 1 << leafOrder
        if leaf.count < leafSize {
            leaf.append(Data(count: leafSize - leaf.count))
        }

        let dsdbOffset: UInt32 = 0x20
        let dsdbOrder: UInt32 = 5
        let leafOffset: UInt32 = UInt32(leafSize)
        let rootOffset: UInt32 = UInt32(leafSize * 2)
        let rootOrder: UInt32 = 11
        let rootSize: UInt32 = 1 << rootOrder

        var dsdb = Data()
        dsdb.append(bigEndian(UInt32(2)))
        dsdb.append(bigEndian(UInt32(0)))
        dsdb.append(bigEndian(UInt32(records.count)))
        dsdb.append(bigEndian(UInt32(1)))
        dsdb.append(bigEndian(UInt32(leafSize)))
        dsdb.append(Data(count: 32 - dsdb.count))

        var root = Data()
        root.append(bigEndian(UInt32(3)))
        root.append(bigEndian(UInt32(0)))
        root.append(bigEndian(rootOffset | rootOrder))
        root.append(bigEndian(dsdbOffset | dsdbOrder))
        root.append(bigEndian(leafOffset | leafOrder))
        root.append(Data(count: (256 - 3) * 4))
        root.append(bigEndian(UInt32(1)))
        root.append(UInt8(4))
        root.append(Data("DSDB".utf8))
        root.append(bigEndian(UInt32(1)))

        var freeLists = [[UInt32]](repeating: [], count: 32)
        var cursor: UInt32 = 0x40
        while cursor < leafOffset {
            let order = UInt32(cursor.trailingZeroBitCount)
            freeLists[Int(order)].append(cursor)
            cursor += (1 << order)
        }
        let endOfRoot = rootOffset + rootSize
        let totalSpanOrder = leafOrder + 2
        let totalSpan = UInt32(1 << totalSpanOrder)
        cursor = endOfRoot
        while cursor < totalSpan {
            var order = UInt32(cursor.trailingZeroBitCount)
            while cursor + (1 << order) > totalSpan { order -= 1 }
            freeLists[Int(order)].append(cursor)
            cursor += (1 << order)
        }
        for order in Int(totalSpanOrder)..<31 {
            freeLists[order].append(UInt32(1 << order))
        }
        for bucket in freeLists {
            root.append(bigEndian(UInt32(bucket.count)))
            for off in bucket {
                root.append(bigEndian(off))
            }
        }
        guard root.count <= Int(rootSize) else {
            fail("internal error: DS_Store root block overflow")
        }
        root.append(Data(count: Int(rootSize) - root.count))

        let totalFileSize = 4 + Int(rootOffset + rootSize)
        var file = Data(count: totalFileSize)
        func writeAt(_ fileOffset: Int, _ bytes: Data) {
            file.replaceSubrange(fileOffset..<(fileOffset + bytes.count), with: bytes)
        }

        writeAt(0, bigEndian(UInt32(1)))
        var budHeader = Data()
        budHeader.append(Data("Bud1".utf8))
        budHeader.append(bigEndian(rootOffset))
        budHeader.append(bigEndian(rootSize))
        budHeader.append(bigEndian(rootOffset))
        writeAt(4, budHeader)
        writeAt(4 + Int(dsdbOffset), dsdb)
        writeAt(4 + Int(leafOffset), leaf)
        writeAt(4 + Int(rootOffset), root)

        return file
    }

    static func bigEndian<T: FixedWidthInteger>(_ value: T) -> Data {
        var v = value.bigEndian
        return Data(bytes: &v, count: MemoryLayout<T>.size)
    }

    static func parseInt(_ s: String, _ name: String) -> Int {
        guard let v = Int(s) else { fail("invalid integer for \(name): \(s)") }
        return v
    }

    static func parseUInt32(_ s: String, _ name: String) -> UInt32 {
        guard let v = UInt32(s) else { fail("invalid uint32 for \(name): \(s)") }
        return v
    }

    static func parseDouble(_ s: String, _ name: String) -> Double {
        guard let v = Double(s) else { fail("invalid number for \(name): \(s)") }
        return v
    }

    static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data((message + "\n").utf8))
        exit(1)
    }
}
