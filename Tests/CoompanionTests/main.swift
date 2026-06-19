// Test entry point. Each task adds a `run<Suite>Tests(t)` call here.
let t = TestRunner()

runSmokeTests(t)
runCommandTests(t)
runSeededGeneratorTests(t)
runPersonalityConfigTests(t)
runTransitionTableTests(t)
runBehaviorBrainTests(t)
runAnimationManifestTests(t)
runSpriteSheetSlicerTests(t)
runAudioLibraryTests(t)
runScreenGeometryTests(t)
runAITypesTests(t)
runOllamaPlannerTests(t)

t.finish()
