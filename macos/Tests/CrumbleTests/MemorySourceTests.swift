import apfelkern
import Testing

@Test func memorySourcesReadAsPlainLabels() {
    #expect(memorySourceLabel(nil) == nil)
    #expect(memorySourceLabel(MemorySource(kind: "task", name: "Morning brief")) == "From the automation Morning brief")
    #expect(memorySourceLabel(MemorySource(kind: "owner")) == "Added by you")
}
