extension Sequence {
    /// The first answer that there is. Each one is asked once, in order, and nobody after the first who answers.
    /// `lazy.compactMap { }.first` asks him who answers twice, and the program stops when the second answer is none.
    func firstResult<T>(_ answer: (Element) throws -> T?) rethrows -> T? {
        for e in self { if let a = try answer(e) { return a } }
        return nil
    }
}
