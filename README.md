# SPFKXML

Reads, edits and writes XML as value types, keeping what an edit does not touch: comments, CDATA sections, processing instructions and whitespace.

## Scope

For changing part of a document someone else wrote, such as metadata embedded in a media file, and writing the rest back as it was. Parsing is Foundation's `XMLParser`; everything above it is `Sendable` value types.

An edited document is equivalent, not byte-identical. Attribute order, a DOCTYPE, whitespace outside the root and the difference between `<e></e>` and `<e/>` are not kept, and line breaks are written as LF. When nothing was edited and the bytes matter, keep the original text.

There is no XPath, namespace resolution, DTD validation or streaming.

## About

[Spongefork](https://spongefork.com) is a small software studio in Portland, Oregon. Founded in [1999](https://spongefork.com/history/) by musician and developer [Ryan Francesconi](https://ryanfrancesconi.com/), Spongefork began as a live audio improvisation instrument of the same name. From 2026, it returns as a home for media tools and experiments for anyone curating collections of sound, photos or video. Alongside the apps, Spongefork shares open source components on [GitHub](https://github.com/ryanfrancesconi).
