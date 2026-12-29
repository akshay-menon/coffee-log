#!/bin/bash
set -eu
cd "$(dirname "$0")/../.."
mkdir -p build
xcrun swiftc -swift-version 5 -default-isolation MainActor \
  CoffeeLog/Models/{BrewLibrary,BrewPlan,BrewingGear,Coffee,CoffeeEnums,CoffeeGuide,FlavorWheel,OdeDial,Tasting}.swift \
  CoffeeLog/Services/{NoteMatcher,BrewResearch,CoffeeGuideGenerator,BrewPlanGenerator,ClaudeClient,KeychainStore}.swift \
  "CoffeeLog/Preview Content/SampleData.swift" Tests/BrewResearch/main.swift -o build/BrewResearchTests
build/BrewResearchTests
