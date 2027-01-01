import Foundation

/// The same thing entered twice in the kit. Found, shown, and merged only
/// when asked: the oldest one stays and takes what the others knew.
nonisolated enum KitDuplicates {
    struct Group: Identifiable, Equatable, Sendable {
        let keeper: UUID
        let extras: [UUID]
        let name: String
        var id: UUID { keeper }
    }

    static func equipment(_ items: [Equipment]) -> [Group] {
        groups(items, created: \.createdAt, name: \.displayName) { item in
            let ref = item.grinderRef ?? item.brewerRef
            return "\(item.kind.rawValue)|\(ref ?? folded(item.displayName))"
        }
    }

    static func waters(_ items: [WaterProfile]) -> [Group] {
        groups(items, created: \.createdAt, name: \.displayName) { water in
            // Same name, other minerals: two waters.
            let ions = [water.tds, water.calcium, water.magnesium, water.sodium, water.bicarbonate, water.potassium]
                .map { $0.map { String($0) } ?? "-" }
                .joined(separator: ",")
            return "\(water.source.rawValue)|\(folded(water.displayName))|\(ions)"
        }
    }

    static func filters(_ items: [FilterStock]) -> [Group] {
        groups(items, created: \.createdAt, name: \.displayName) { stock in
            "\(stock.modelId ?? folded(stock.displayName))|\(stock.size.lowercased())"
        }
    }

    /// The kept piece with the gaps filled from the others.
    static func merged(_ keeper: Equipment, with extras: [Equipment]) -> Equipment {
        var out = keeper
        for extra in extras {
            for method in extra.isDefaultFor where !out.isDefaultFor.contains(method) { out.isDefaultFor.append(method) }
            for range in extra.ranges where out.range(for: range.method) == nil { out.ranges.append(range) }
            for filter in extra.filters where !out.filters.contains(filter) { out.filters.append(filter) }
            if out.acceptsFilterShapes.isEmpty { out.acceptsFilterShapes = extra.acceptsFilterShapes }
            out.grinderRef = out.grinderRef ?? extra.grinderRef
            out.brewerRef = out.brewerRef ?? extra.brewerRef
            out.brewerType = out.brewerType ?? extra.brewerType
            out.burrType = out.burrType ?? extra.burrType
            out.burrMm = out.burrMm ?? extra.burrMm
            out.adjustment = out.adjustment ?? extra.adjustment
            out.stepsPerRotation = out.stepsPerRotation ?? extra.stepsPerRotation
            out.makerMicronsPerStep = out.makerMicronsPerStep ?? extra.makerMicronsPerStep
            out.size = out.size ?? extra.size
            out.basketG = out.basketG ?? extra.basketG
            out.pressureBar = out.pressureBar ?? extra.pressureBar
            let note = extra.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            if !note.isEmpty, !out.notes.contains(note) {
                out.notes = out.notes.isEmpty ? note : "\(out.notes)\n\(note)"
            }
        }
        return out
    }

    /// The same brew naming the kept pieces. Nil when it named no duplicate.
    static func redirected(_ brew: Brew, _ ids: [UUID: UUID]) -> Brew? {
        var out = brew
        out.equipmentIDs = unique(brew.equipmentIDs.map { ids[$0] ?? $0 })
        out.waterProfileID = brew.waterProfileID.map { ids[$0] ?? $0 }
        out.filterStockId = brew.filterStockId.map { ids[$0] ?? $0 }
        out.grind.grinderId = brew.grind.grinderId.map { ids[$0] ?? $0 }
        if let steps = brew.recipeSnapshot?.steps { out.recipeSnapshot?.steps = redirected(steps, ids) }
        return out == brew ? nil : out
    }

    static func redirected(_ recipe: Recipe, _ ids: [UUID: UUID]) -> Recipe? {
        var out = recipe
        out.grind?.grinderId = recipe.grind?.grinderId.map { ids[$0] ?? $0 }
        out.steps = redirected(recipe.steps, ids)
        return out == recipe ? nil : out
    }

    private static func redirected(_ steps: [RecipeStep], _ ids: [UUID: UUID]) -> [RecipeStep] {
        steps.map { step in
            var step = step
            step.accessoryIDs = unique(step.accessoryIDs.map { ids[$0] ?? $0 })
            return step
        }
    }

    private static func unique(_ ids: [UUID]) -> [UUID] {
        var seen: Set<UUID> = []
        return ids.filter { seen.insert($0).inserted }
    }

    private static func groups<Item: Identifiable>(
        _ items: [Item],
        created: (Item) -> Date,
        name: (Item) -> String,
        key: (Item) -> String
    ) -> [Group] where Item.ID == UUID {
        Dictionary(grouping: items, by: key).values
            .filter { $0.count > 1 }
            .map { same in
                let sorted = same.sorted { created($0) < created($1) }
                return Group(keeper: sorted[0].id, extras: sorted.dropFirst().map(\.id), name: name(sorted[0]))
            }
            .sorted { $0.name < $1.name }
    }

    private static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .filter { $0.isLetter || $0.isNumber }
    }
}

extension SetupStore {
    var duplicateGroups: [KitDuplicates.Group] {
        KitDuplicates.equipment(equipment) + KitDuplicates.waters(waterProfiles) + KitDuplicates.filters(filterStock)
    }

    /// Merges what looks the same and returns where each removed id went, so
    /// past brews and recipes keep naming their kit.
    func mergeDuplicates() -> [UUID: UUID] {
        var moved: [UUID: UUID] = [:]
        for group in KitDuplicates.equipment(equipment) {
            guard let keeper = equipment(id: group.keeper) else { continue }
            let extras = group.extras.compactMap { equipment(id: $0) }
            update(KitDuplicates.merged(keeper, with: extras))
            for extra in extras {
                moved[extra.id] = keeper.id
                for calibration in calibrations where calibration.grinderID == extra.id {
                    guard self.calibration(grinderID: keeper.id, method: calibration.method) == nil else {
                        delete(calibration)
                        continue
                    }
                    var updated = calibration
                    updated.grinderID = keeper.id
                    delete(calibration)
                    record(updated)
                }
                for var stock in filterStock where stock.isDefaultFor.contains(extra.id) {
                    stock.isDefaultFor.removeAll { $0 == extra.id || $0 == keeper.id }
                    let taken = filterStock.contains { $0.id != stock.id && $0.isDefaultFor.contains(keeper.id) }
                    if !taken { stock.isDefaultFor.append(keeper.id) }
                    update(stock)
                }
                delete(extra)
            }
        }
        for group in KitDuplicates.waters(waterProfiles) {
            let extras = group.extras.compactMap { waterProfile(id: $0) }
            if let keeper = waterProfile(id: group.keeper), extras.contains(where: \.isDefault) { makeDefault(keeper) }
            for extra in extras {
                moved[extra.id] = group.keeper
                delete(extra)
            }
        }
        for group in KitDuplicates.filters(filterStock) {
            guard var keeper = filterStock(id: group.keeper) else { continue }
            for extra in group.extras.compactMap({ filterStock(id: $0) }) {
                for brewer in extra.isDefaultFor where !keeper.isDefaultFor.contains(brewer) { keeper.isDefaultFor.append(brewer) }
                moved[extra.id] = keeper.id
                delete(extra)
            }
            update(keeper)
        }
        return moved
    }

    /// The paper already in the kit, or this one added.
    @discardableResult
    func adopt(_ stock: FilterStock, defaultFor brewerID: UUID) -> FilterStock {
        guard let owned = filterStock.first(where: { $0.modelId == stock.modelId && $0.size == stock.size }) else {
            add(stock, defaultFor: brewerID)
            return stock
        }
        if !filterStock.contains(where: { $0.isDefaultFor.contains(brewerID) }) {
            setDefault(owned, for: brewerID, on: true)
        }
        return owned
    }

    /// The water already on file, or this one added.
    @discardableResult
    func adopt(_ profile: WaterProfile) -> WaterProfile {
        let owned = waterProfiles.first { known in
            if let ref = profile.waterRef { return known.waterRef == ref }
            return known.source == profile.source
                && known.displayName.caseInsensitiveCompare(profile.displayName) == .orderedSame
        }
        if let owned { return owned }
        add(profile)
        return profile
    }
}
