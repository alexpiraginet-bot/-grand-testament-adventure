// Only the part of SwiftUI, UIKit and AVFoundation that the app uses, to find mistakes of names and types on Linux.
@_exported import Foundation
@_exported import Observation
@MainActor public protocol View { associatedtype Body: View; @ViewBuilder @MainActor var body: Body { get } }
extension Never: View { public var body: Never { fatalError() } }
public struct Leaf: View { public nonisolated init() {}; public var body: Never { fatalError() } }
extension Optional: View where Wrapped: View { public var body: Never { fatalError() } }
public struct Pack<each T>: View { nonisolated init() {}; public var body: Never { fatalError() } }
public struct Either<A: View, B: View>: View { nonisolated init() {}; public var body: Never { fatalError() } }
@resultBuilder public enum ViewBuilder {
    public static func buildBlock() -> Leaf { Leaf() }
    public static func buildExpression<V: View>(_ v: V) -> V { v }
    public static func buildBlock<V: View>(_ v: V) -> V { v }
    public static func buildBlock<each V: View>(_ v: repeat each V) -> Pack<repeat each V> { Pack() }
    public static func buildIf<V: View>(_ v: V?) -> V? { v }
    public static func buildEither<A: View, B: View>(first: A) -> Either<A, B> { Either() }
    public static func buildEither<A: View, B: View>(second: B) -> Either<A, B> { Either() }
}
@MainActor public protocol Scene { associatedtype B; @MainActor var body: B { get } }
public struct WindowGroup<C: View>: Scene { public init(@ViewBuilder content: () -> C) {}; public var body: Int { 0 } }
@MainActor public protocol App { associatedtype S: Scene; @MainActor var body: S { get }; init() }
@propertyWrapper public struct State<T> { public init(wrappedValue: T) { self.wrappedValue = wrappedValue }; public init(initialValue: T) { wrappedValue = initialValue }
    public var wrappedValue: T { get { fatalError() } nonmutating set {} }; public var projectedValue: Binding<T> { fatalError() } }
extension State where T: ExpressibleByNilLiteral { public init() { self.init(wrappedValue: nil) } }
@propertyWrapper @dynamicMemberLookup public struct Binding<T> { public init() {}; public var wrappedValue: T { get { fatalError() } nonmutating set {} }; public var projectedValue: Binding<T> { self }
    public subscript<U>(dynamicMember k: WritableKeyPath<T, U>) -> Binding<U> { fatalError() } }
@propertyWrapper @dynamicMemberLookup public struct Bindable<T: AnyObject> { public init(wrappedValue: T) { self.wrappedValue = wrappedValue }; public var wrappedValue: T; public var projectedValue: Bindable<T> { self }
    public subscript<U>(dynamicMember k: ReferenceWritableKeyPath<T, U>) -> Binding<U> { fatalError() } }
@propertyWrapper public struct Environment<T> { public init(_ k: KeyPath<EnvironmentValues, T>) {}; public var wrappedValue: T { fatalError() } }
public struct EnvironmentValues { public var scenePhase: ScenePhase { .active }; public var verticalSizeClass: UserInterfaceSizeClass? { nil }; public var dynamicTypeSize: DynamicTypeSize { .large }; public var accessibilityReduceMotion: Bool { false } }
public enum DynamicTypeSize: Int, Comparable, Sendable { case xSmall, small, medium, large, xLarge, xxLarge, xxxLarge, accessibility1, accessibility2; public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }; public var isAccessibilitySize: Bool { false } }
public struct Animation: Sendable { public static func easeInOut(duration: Double) -> Animation { Animation() }; public static func easeOut(duration: Double) -> Animation { Animation() }; public static func easeIn(duration: Double) -> Animation { Animation() } }
public struct AnyTransition { @MainActor public static let opacity = AnyTransition() }
public struct EquatableView<C: View & Equatable>: View { nonisolated init() {}; public var body: Never { fatalError() } }
extension View where Self: Equatable { public func equatable() -> EquatableView<Self> { EquatableView() } }
extension View {
    public func dynamicTypeSize(_ r: PartialRangeThrough<DynamicTypeSize>) -> some View { self }; public func dynamicTypeSize(_ s: DynamicTypeSize) -> some View { self }
    public func scaleEffect(_ s: CGFloat) -> some View { self }; public func id<I: Hashable>(_ i: I) -> some View { self }; public func aspectRatio(_ r: CGFloat?, contentMode: ContentMode) -> some View { self }
    public func animation<V: Equatable>(_ a: Animation?, value: V) -> some View { self }; public func transition(_ t: AnyTransition) -> some View { self }
    public func shadow(color: Color, radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> some View { self }
}
public enum UserInterfaceSizeClass { case compact, regular }
public enum ScenePhase { case active, inactive, background }
public enum Axis { public struct Set: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let vertical = Set(rawValue: 1), horizontal = Set(rawValue: 2) } }
public enum Edge { public struct Set: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }
    public static let horizontal = Set(rawValue: 1), vertical = Set(rawValue: 2), top = Set(rawValue: 4), bottom = Set(rawValue: 8), leading = Set(rawValue: 16), trailing = Set(rawValue: 32), all = Set(rawValue: 63) } }
public struct Alignment: Sendable { public static let center = Alignment(), leading = Alignment(), trailing = Alignment(), top = Alignment(), bottom = Alignment(), topTrailing = Alignment(), topLeading = Alignment(), bottomLeading = Alignment(), bottomTrailing = Alignment() }
public struct HorizontalAlignment: Sendable { public static let center = Self(), leading = Self(), trailing = Self() }
public struct VerticalAlignment: Sendable { public static let center = Self(), top = Self(), bottom = Self(), firstTextBaseline = Self() }
public enum TextAlignment { case center, leading, trailing }
public struct Angle: Sendable { public static func degrees(_ d: Double) -> Angle { Angle() }; public static let zero = Angle() }
public protocol ShapeStyle: Sendable {}
public nonisolated struct Color: ShapeStyle, View, Hashable { public enum RGBColorSpace { case sRGB }
    public init(_ s: RGBColorSpace = .sRGB, red: Double, green: Double, blue: Double, opacity: Double = 1) {}
    
    public func opacity(_ o: Double) -> Color { self }; @MainActor public var body: Never { fatalError() } }
extension ShapeStyle where Self == Color { public static var white: Color { Color(red: 1, green: 1, blue: 1) }; public static var black: Color { white }; public static var clear: Color { white } }
public struct Material: ShapeStyle { }
extension ShapeStyle where Self == Material { public static var ultraThinMaterial: Material { Material() } }
@MainActor public protocol Shape: View {}
extension Shape { public var body: Never { fatalError() }
    public func fill<S: ShapeStyle>(_ s: S) -> some View { Leaf() }; public func stroke<S: ShapeStyle>(_ s: S, lineWidth: CGFloat = 1) -> some View { Leaf() }
    public func stroke<S: ShapeStyle>(_ s: S, style: StrokeStyle) -> some View { Leaf() } }
public struct Rectangle: Shape { public init() {} }
public struct Circle: Shape { public init() {} }
public struct Capsule: Shape { public init() {} }
public struct RoundedRectangle: Shape { public init(cornerRadius: CGFloat) {} }
extension Shape where Self == Circle { public static var circle: Circle { .init() } }
public enum CGLineCap: Sendable { case round, butt, square }
public enum CGLineJoin: Sendable { case round, miter, bevel }
public struct StrokeStyle: Sendable { public init(lineWidth: CGFloat = 1, lineCap: CGLineCap = .butt, lineJoin: CGLineJoin = .miter, dash: [CGFloat] = []) {} }
public struct CGAffineTransform: Sendable { public init(scaleX: CGFloat, y: CGFloat) {}; public init(rotationAngle: CGFloat) {}; public init(translationX: CGFloat, y: CGFloat) {}; public func concatenating(_ t: CGAffineTransform) -> CGAffineTransform { t } }
public struct Path: Shape { public nonisolated init() {}; public nonisolated init(ellipseIn r: CGRect) {}; public nonisolated init(roundedRect r: CGRect, cornerRadius: CGFloat) {}; public nonisolated init(_ r: CGRect) {}
    public nonisolated mutating func move(to p: CGPoint) {}; public nonisolated mutating func addLine(to p: CGPoint) {}; public nonisolated mutating func addLines(_ p: [CGPoint]) {}; public nonisolated mutating func closeSubpath() {}
    public nonisolated mutating func addQuadCurve(to p: CGPoint, control c: CGPoint) {}; public nonisolated mutating func addRoundedRect(in r: CGRect, cornerSize: CGSize) {}; public nonisolated mutating func addEllipse(in r: CGRect) {}
    public nonisolated func applying(_ t: CGAffineTransform) -> Path { self } }
public struct Font: Sendable { public enum Weight: Sendable { case regular, medium, semibold, bold, heavy }; public enum Design: Sendable { case serif, rounded, monospaced, `default` }
    public enum TextStyle: Sendable { case largeTitle, title, title2, title3, headline, subheadline, body, callout, footnote, caption, caption2 }
    public static let largeTitle = Font(), title = Font(), title2 = Font(), title3 = Font(), headline = Font(), subheadline = Font(), body = Font(), callout = Font(), footnote = Font(), caption = Font(), caption2 = Font()
    public static func system(_ s: TextStyle, design: Design? = nil) -> Font { Font() }; public static func system(size: CGFloat, weight: Weight? = nil, design: Design? = nil) -> Font { Font() }
    public func weight(_ w: Weight) -> Font { self }; public func italic() -> Font { self }; public func monospaced() -> Font { self }; public func monospacedDigit() -> Font { self } }
public struct Text: View { public init(_ s: String) {}; public var body: Never { fatalError() }
    public func font(_ f: Font?) -> Text { self }; public func foregroundStyle<S: ShapeStyle>(_ s: S) -> Text { self }; public func monospacedDigit() -> Text { self }; public func kerning(_ k: CGFloat) -> Text { self }; public func italic() -> Text { self }
    public func bold() -> Text { self }; public static func + (a: Text, b: Text) -> Text { a } }
public struct Image: View { public init(systemName: String) {}; public init(uiImage: UIImage) {}; public var body: Never { fatalError() }; public func resizable() -> Image { self } }
public struct Label: View { public init(_ s: String, systemImage: String) {}; public var body: Never { fatalError() } }
public struct Spacer: View { public init(minLength: CGFloat? = nil) {}; public var body: Never { fatalError() } }
public struct Divider: View { public init() {}; public var body: Never { fatalError() } }
public struct VStack<C: View>: View { public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
public struct HStack<C: View>: View { public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
public protocol Layout {}
public struct HStackLayout: Layout { public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil) {} }
public struct VStackLayout: Layout { public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil) {} }
@MainActor public struct AnyLayout: Layout { public init<L: Layout>(_ layout: L) {}; public func callAsFunction<V: View>(@ViewBuilder _ content: () -> V) -> some View { VStack(content: content) } }
public struct ZStack<C: View>: View { public init(alignment: Alignment = .center, @ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
public struct Group<C: View>: View { public init(@ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
public struct ScrollView<C: View>: View { public init(_ a: Axis.Set = .vertical, showsIndicators: Bool = true, @ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
public struct ForEach<D: RandomAccessCollection, ID: Hashable, C: View>: View { public var body: Never { fatalError() }
    public init(_ d: D, id: KeyPath<D.Element, ID>, @ViewBuilder content: @escaping (D.Element) -> C) {} }
extension ForEach where D.Element: Identifiable, ID == D.Element.ID { public init(_ d: D, @ViewBuilder content: @escaping (D.Element) -> C) {} }
public struct GridItem { public enum Size { case flexible(minimum: CGFloat = 10, maximum: CGFloat = .infinity), adaptive(minimum: CGFloat, maximum: CGFloat = .infinity) }; public init(_ s: Size = .flexible(), spacing: CGFloat? = nil) {} }
public struct LazyVGrid<C: View>: View { public init(columns: [GridItem], spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
public struct GeometryProxy { public var size: CGSize { .zero } }
public struct GeometryReader<C: View>: View { public init(@ViewBuilder content: @escaping (GeometryProxy) -> C) {}; public var body: Never { fatalError() } }
public struct DisclosureGroup<L: View, C: View>: View { public init(@ViewBuilder content: @escaping () -> C, @ViewBuilder label: () -> L) {}; public var body: Never { fatalError() } }
public struct Toggle: View { public init(_ s: String, isOn: Binding<Bool>) {}; public var body: Never { fatalError() } }
public struct Link: View { public init(_ s: String, destination: URL) {}; public init<L: View>(destination: URL, @ViewBuilder label: () -> L) {}; public var body: Never { fatalError() } }
public struct Slider: View { public init<V: BinaryFloatingPoint>(value: Binding<V>, in r: ClosedRange<V>, step: V.Stride = 1) {}; public var body: Never { fatalError() } }
public struct Picker<T: Hashable, C: View>: View { public init(_ s: String, selection: Binding<T>, @ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
public struct ProgressView<L: View>: View { public var body: Never { fatalError() }; public init<V: BinaryFloatingPoint>(value: V?, total: V = 1, @ViewBuilder label: () -> L) {} }
extension ProgressView where L == Leaf { public init() {}; public init<V: BinaryFloatingPoint>(value: V?, total: V = 1) {} }
public struct ButtonRole { public static let destructive = ButtonRole() }
public struct Button<L: View>: View { public init(action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> L) {}; public var body: Never { fatalError() } }
extension Button where L == Text { public init(_ s: String, action: @escaping @MainActor () -> Void) {} }
public struct ButtonStyleConfiguration { public struct Label: View { public nonisolated init() {}; public var body: Never { fatalError() } }; public let label = Label(); public let isPressed = false }
@MainActor public protocol ButtonStyle { associatedtype B: View; typealias Configuration = ButtonStyleConfiguration; @ViewBuilder func makeBody(configuration: Configuration) -> B }
public struct MenuPicker { public static let menu = MenuPicker(), segmented = MenuPicker() }
public struct Traits: OptionSet { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let isSelected = Traits(rawValue: 1), isHeader = Traits(rawValue: 2), isStaticText = Traits(rawValue: 4) }
public enum Visibility { case hidden, visible, automatic }
public enum ChildBehavior { case ignore, combine, contain }
public struct Bounce { public static let basedOnSize = Bounce() }
extension View {
    public func font(_ f: Font?) -> some View { self }; public func foregroundStyle<S: ShapeStyle>(_ s: S) -> some View { self }; public func monospacedDigit() -> some View { self }; public func lineLimit(_ n: Int?) -> some View { self }
    public func padding(_ n: CGFloat) -> some View { self }; public func padding(_ e: Edge.Set = .all, _ n: CGFloat? = nil) -> some View { self }
    public func background<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { self }
    public func background<S: ShapeStyle, T: Shape>(_ s: S, in t: T) -> some View { self }; public func background<S: ShapeStyle>(_ s: S) -> some View { self }; @_disfavoredOverload public func background<V: View>(_ v: V) -> some View { self }
    public func overlay<V: View>(_ v: V) -> some View { self }; public func overlay<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { self }
    public func frame(width: CGFloat? = nil, height: CGFloat? = nil, alignment: Alignment = .center) -> some View { self }
    public func frame(minWidth: CGFloat? = nil, idealWidth: CGFloat? = nil, maxWidth: CGFloat? = nil, minHeight: CGFloat? = nil, idealHeight: CGFloat? = nil, maxHeight: CGFloat? = nil, alignment: Alignment = .center) -> some View { self }
    public func opacity(_ o: Double) -> some View { self }; public func offset(_ s: CGSize) -> some View { self }; public func offset(x: CGFloat = 0, y: CGFloat = 0) -> some View { self }; public func position(_ p: CGPoint) -> some View { self }
    public func clipShape<S: Shape>(_ s: S) -> some View { self }; public func contentShape<S: Shape>(_ s: S) -> some View { self }; public func ignoresSafeArea() -> some View { self }; public func ignoresSafeArea(edges: Edge.Set) -> some View { self }; public func allowsHitTesting(_ b: Bool) -> some View { self }
    public func rotationEffect(_ a: Angle) -> some View { self }; public func tint(_ c: Color?) -> some View { self }; public func multilineTextAlignment(_ a: TextAlignment) -> some View { self }; public func minimumScaleFactor(_ n: CGFloat) -> some View { self }
    public func fixedSize(horizontal: Bool, vertical: Bool) -> some View { self }; public func fixedSize() -> some View { self }; public func layoutPriority(_ value: Double) -> some View { self }; public func scaledToFit() -> some View { self }; public func shadow(radius: CGFloat) -> some View { self }
    public func buttonStyle<S: ButtonStyle>(_ s: S) -> some View { self }; public func pickerStyle(_ s: MenuPicker) -> some View { self }; public func disabled(_ b: Bool) -> some View { self }; public func tag<V: Hashable>(_ v: V) -> some View { self }
    public func gesture<G: Gesture>(_ g: G) -> some View { self }; public func simultaneousGesture<G: Gesture>(_ g: G) -> some View { self }; public func onTapGesture(perform: @escaping () -> Void) -> some View { self }
    public func onChange<V: Equatable>(of v: V, initial: Bool = false, _ f: @escaping (V, V) -> Void) -> some View { self }; public func onAppear(perform: @escaping () -> Void) -> some View { self }; public func onDisappear(perform: @escaping () -> Void) -> some View { self }
    public func task(_ f: @escaping @MainActor () async -> Void) -> some View { self }; public func scrollBounceBehavior(_ b: Bounce) -> some View { self }
    public func defersSystemGestures(on e: Edge.Set) -> some View { self }; public func persistentSystemOverlays(_ v: Visibility) -> some View { self }; public func statusBarHidden(_ b: Bool = true) -> some View { self }; public func scrollContentBackground(_ v: Visibility) -> some View { self }
    public func accessibilityLabel(_ s: String) -> some View { self }; public func accessibilityIdentifier(_ s: String) -> some View { self }; public func accessibilityHidden(_ b: Bool) -> some View { self }; public func accessibilityAction(_ f: @escaping () -> Void) -> some View { self }
    public func accessibilityHint(_ s: String) -> some View { self }
    public func accessibilityAddTraits(_ t: Traits) -> some View { self }; public func accessibilityElement(children: ChildBehavior = .ignore) -> some View { self }; public func accessibilityValue(_ s: String) -> some View { self }
}
@MainActor public protocol Gesture { associatedtype Value }
public struct Tracked<V>: Gesture { nonisolated init() {}; public typealias Value = V; public func onChanged(_ f: @escaping (V) -> Void) -> Tracked<V> { self }; public func onEnded(_ f: @escaping (V) -> Void) -> Tracked<V> { self } }
public struct DragGesture: Gesture { public struct Value { public var translation: CGSize, location, startLocation: CGPoint }; public init(minimumDistance: CGFloat = 10) {}; public func onChanged(_ f: @escaping (Value) -> Void) -> Tracked<Value> { Tracked() }; public func onEnded(_ f: @escaping (Value) -> Void) -> Tracked<Value> { Tracked() } }
public struct MagnifyGesture: Gesture { public struct Value { public var magnification: CGFloat; public var startLocation: CGPoint }; public init() {}; public func onChanged(_ f: @escaping (Value) -> Void) -> Tracked<Value> { Tracked() }; public func onEnded(_ f: @escaping (Value) -> Void) -> Tracked<Value> { Tracked() } }
public struct SpatialTapGesture: Gesture { public struct Value { public var location: CGPoint }; public init() {}; public func onEnded(_ f: @escaping (Value) -> Void) -> Tracked<Value> { Tracked() } }
public struct SimultaneousGesture<A: Gesture, B: Gesture>: Gesture { public typealias Value = Int; public init(_ a: A, _ b: B) {} }
public struct GraphicsContext { public struct Shading { public static func color(_ c: Color) -> Shading { Shading() } }
    public struct ResolvedText { public func measure(in s: CGSize) -> CGSize { s } }
    public func fill(_ p: Path, with s: Shading) {}; public func stroke(_ p: Path, with s: Shading, lineWidth: CGFloat = 1) {}; public func stroke(_ p: Path, with s: Shading, style: StrokeStyle) {}
    public func draw(_ i: Image, in r: CGRect) {}; public func draw(_ t: ResolvedText, at p: CGPoint) {}; public func draw(_ t: Text, at p: CGPoint) {}; public func resolve(_ t: Text) -> ResolvedText { ResolvedText() } }
public struct Canvas: View { public init(_ f: @escaping (inout GraphicsContext, CGSize) -> Void) {}; public var body: Never { fatalError() } }

// UIKit
public final class UIImage { init() {}; public convenience init?(data: Data) { nil }; public init?(contentsOfFile: String) { nil }; public init?(named: String) { nil } }
// AVFoundation
public final class AVAudioFormat: @unchecked Sendable { public init?(standardFormatWithSampleRate: Double, channels: UInt32) {}; public var sampleRate: Double { 0 }; public var channelCount: UInt32 { 1 } }
public class AVAudioNode {}
public struct AudioBuffer { public var mData: UnsafeMutableRawPointer? }
public struct AudioBufferList {}
public struct UnsafeMutableAudioBufferListPointer { public init(_ p: UnsafeMutablePointer<AudioBufferList>) {}; public var count: Int { 0 }; public subscript(i: Int) -> AudioBuffer { fatalError() } }
public typealias OSStatus = Int32; public let noErr: OSStatus = 0
public final class AVAudioSourceNode: AVAudioNode { public init(format: AVAudioFormat, renderBlock: @escaping (UnsafeMutablePointer<Bool>, UnsafePointer<Int>, UInt32, UnsafeMutablePointer<AudioBufferList>) -> OSStatus) {} }
public final class AVAudioMixerNode: AVAudioNode {}
public final class AVAudioEngine { public init() {}; public func attach(_ n: AVAudioNode) {}; public func connect(_ a: AVAudioNode, to b: AVAudioNode, format: AVAudioFormat?) {}; public let mainMixerNode = AVAudioMixerNode(); public var isRunning: Bool { false }; public func start() throws {}; public func pause() {} }
public final class AVAudioSession { public static func sharedInstance() -> AVAudioSession { AVAudioSession() }; public enum Category { case ambient, playback }; public enum Mode { case `default` }; public func setCategory(_ c: Category, mode: Mode) throws {}; public func setActive(_ b: Bool) throws {}
    public static let interruptionNotification = Notification.Name("i") }
extension Notification.Name { public static let AVAudioEngineConfigurationChange = Notification.Name("c") }
public final class AVAudioFile { public init(forReading: URL) throws { throw CocoaError(.fileReadUnknown) }; public var processingFormat: AVAudioFormat { fatalError() }; public var length: Int64 { 0 }; public func read(into b: AVAudioPCMBuffer) throws {} }
public typealias AVAudioFrameCount = UInt32
public final class AVAudioPCMBuffer { public init?(pcmFormat: AVAudioFormat, frameCapacity: UInt32) {}; public var frameLength: UInt32 { 0 }; public var floatChannelData: UnsafePointer<UnsafeMutablePointer<Float>>? { nil } }

public typealias CFData = Foundation.NSData
public final class CGDataProvider { public init?(data: CFData) {} }
public struct CGColorSpace {}
public func CGColorSpaceCreateDeviceRGB() -> CGColorSpace { .init() }
public enum CGImageAlphaInfo: UInt32 { case noneSkipLast = 5 }
public struct CGBitmapInfo { public init(rawValue: UInt32) {} }
public enum CGColorRenderingIntent { case defaultIntent }
public final class CGImage {
    public init?(width: Int, height: Int, bitsPerComponent: Int, bitsPerPixel: Int, bytesPerRow: Int, space: CGColorSpace, bitmapInfo: CGBitmapInfo, provider: CGDataProvider, decode: UnsafePointer<CGFloat>?, shouldInterpolate: Bool, intent: CGColorRenderingIntent) {}
}
extension UIImage { public convenience init(cgImage: CGImage) { self.init() } }

public struct ViewThatFits<C: View>: View { public init(in a: Axis.Set = .vertical, @ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
@MainActor public enum UIAccessibility { public static var isReduceMotionEnabled = false }
public struct Gradient { public struct Stop { public init(color: Color, location: CGFloat) {} } }
public struct EllipticalGradient: ShapeStyle, View { public init(stops: [Gradient.Stop]) {}; public var body: Never { fatalError() } }

public struct CMTime: Sendable { public init(value: Int64, timescale: Int32) {}; public var seconds: Double { 0 } }
public final class AVPlayerItem {}
public final class AVPlayer: @unchecked Sendable { public init(url: URL) {}; public var isMuted = false; public enum ActionAtItemEnd { case advance, pause, none }; public var actionAtItemEnd = ActionAtItemEnd.pause; public var preventsDisplaySleepDuringVideoPlayback = true; public var currentItem: AVPlayerItem? { nil }; public func play() {}; public func pause() {}
    public func addPeriodicTimeObserver(forInterval: CMTime, queue: DispatchQueue?, using block: @escaping @Sendable (CMTime) -> Void) -> Any { 0 }; public func removeTimeObserver(_ o: Any) {} }
extension Notification.Name { public static let AVPlayerItemDidPlayToEndTime = Notification.Name("e"), AVPlayerItemFailedToPlayToEndTime = Notification.Name("f") }
public struct FilmLayer: View { public init(player: AVPlayer, fills: Bool) {}; public var body: Never { fatalError() } }
public enum ContentMode: Sendable { case fit, fill }
