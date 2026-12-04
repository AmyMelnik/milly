import Foundation

/// Picnic sends its screens as a layout tree. Products are the SELLING_UNIT_TILE nodes.
enum PicnicPage {
    /// The `sellingUnit` of every product tile, in the order the screen shows them, without repeats.
    static func sellingUnits(in page: Any?) -> [[String: Any]] {
        var found: [[String: Any]] = []
        var seen = Set<String>()
        walk(page, found: &found, seen: &seen)
        return found
    }

    /// Parsed JSON objects lose their key order, so walking an object's values in whatever order
    /// they come could put a later section's products first. These keys hold the layout in screen
    /// order, so they go first; any other keys follow alphabetically, so the order never shuffles.
    private static let layoutKeys = ["body", "child", "children", "content"]

    private static func walk(_ node: Any?, found: inout [[String: Any]], seen: inout Set<String>) {
        if let dict = node as? [String: Any] {
            if dict["type"] as? String == "SELLING_UNIT_TILE",
               let unit = dict["sellingUnit"] as? [String: Any],
               let id = unit["id"] as? String {
                if seen.insert(id).inserted { found.append(unit) }
                return
            }
            let otherKeys = dict.keys.filter { !layoutKeys.contains($0) }.sorted()
            for key in layoutKeys + otherKeys {
                if let value = dict[key] { walk(value, found: &found, seen: &seen) }
            }
        } else if let array = node as? [Any] {
            for value in array { walk(value, found: &found, seen: &seen) }
        }
    }
}
