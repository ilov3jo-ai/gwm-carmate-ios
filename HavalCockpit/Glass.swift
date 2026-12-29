import SwiftUI
struct GlassCard<Content:View>: View { @ViewBuilder var content:Content
 var body: some View { content.padding(18).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius:28, style:.continuous)).overlay(RoundedRectangle(cornerRadius:28).stroke(.white.opacity(0.35))) }
}
struct PageHeader: View { var eyebrow:String; var title:String; var subtitle:String
 var body: some View { VStack(alignment:.leading,spacing:6){ Text(eyebrow).font(.caption.bold()).foregroundStyle(.secondary); Text(title).font(.largeTitle.bold()); Text(subtitle).font(.subheadline).foregroundStyle(.secondary) }.frame(maxWidth:.infinity,alignment:.leading) }
}
