import Foundation
import SwiftData
import FolioCore

/// Original literary sample poems and collection for first-launch onboarding or App Store screenshots.
enum SampleLibrarySeeder {
    @MainActor
    static func seedOriginalSampleCollection(in context: ModelContext) {
        let p1 = Poem(
            title: "冬夜窗前",
            body: "灯影落在旧书脊上，\n窗外有极轻的雪声。\n\n  我们把未寄出的句子\n  折进同一枚书签。",
            epigraph: "记于腊月",
            location: "江南旧居"
        )
        let p2 = Poem(
            title: "海风与信",
            body: "潮水退去之后，\n礁石仍记得盐的重量。\n\n  远方来信只写了三行：\n  风好，云低，山色如昨。",
            location: "东海"
        )
        let p3 = Poem(
            title: "无题",
            body: "午后三点，茶凉了一半，\n日光慢慢移过木桌的纹理。\n\n  有些安静不需要命名，\n  像一页留白等待下一阵风。"
        )
        context.insert(p1)
        context.insert(p2)
        context.insert(p3)

        let collection = CollectionService.createCollection(
            title: "冬夜与海风",
            subtitle: "私人诗选 · 乙编",
            authorName: "成册示例",
            summary: "收录三首关于冬夜、书信与留白的短诗。",
            in: context
        )
        collection.coverStyle = CoverStyle.preset(for: .classicCloth)

        CollectionService.addNode(
            kind: .preface,
            title: "自序",
            textContent: "写诗往往是为了替日常留住一点微光。把零散的手稿编排成册，就像替时间缝上一道书脊。",
            to: collection,
            in: context
        )
        CollectionService.addNode(kind: .chapter, title: "第一辑 · 室内", to: collection, in: context)
        CollectionService.addPoems([p1, p3], to: collection, in: context)
        CollectionService.addNode(kind: .chapter, title: "第二辑 · 远行", to: collection, in: context)
        CollectionService.addPoems([p2], to: collection, in: context)
        CollectionService.addNode(
            kind: .afterword,
            title: "后记",
            textContent: "愿每个人都可以拥有一本自己的诗集。",
            to: collection,
            in: context
        )
        try? context.save()
    }
}
