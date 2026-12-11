#include "TestFramework.h"

#include "BackroomsCore/Lore.h"
#include "BackroomsCore/MiniJson.h"

using namespace br;

TEST_CASE("MiniJson parses documents and keeps big integers exact")
{
    const json::FParseResult R = json::Parse(R"({"a": [1, -2.5e3, true, null], "id": 9223372036854775807, "s": "é😀\n"})");
    REQUIRE(R.bOk);
    const json::FValue* A = R.Root.Find("a");
    REQUIRE(A && A->IsArray() && A->Items.size() == 4);
    CHECK(A->Items[1].Text == "-2.5e3");
    CHECK(A->Items[2].Bool);
    CHECK(R.Root.Find("id")->Text == "9223372036854775807");
    CHECK(R.Root.GetInt("id") == 9223372036854775807ll);
    CHECK(R.Root.GetString("s") == "\xC3\xA9\xF0\x9F\x98\x80\n");
}

TEST_CASE("MiniJson rejects malformed input with a position")
{
    for (const char* Bad : {"{", "{\"a\":1,}", "[1 2]", "{\"a\":1,\"a\":2}", "\"unterminated", "01x", "{} {}"})
    {
        const json::FParseResult R = json::Parse(Bad);
        CHECK_MSG(!R.bOk, "accepted: %s", Bad);
        CHECK(!R.Error.empty());
    }
}

namespace
{
    const char* SampleLore = R"({
  "canons": [ {"id": "test", "title": "Test canon", "summary": "Short line for the menu."} ],
  "levels": [
    {"id": "0", "canon": "test", "title": "Start", "verification": "primary",
     "sources": [{"url": "https://example.invalid/0", "revision": "r1"}], "entities": ["e1"]},
    {"id": "x", "canon": "test", "verification": "secondary", "entities": ["ghost"]}
  ],
  "transitions": [
    {"from": "0", "to": "x", "canon": "test", "mechanism": "noclip", "verification": "unverified"},
    {"from": "0", "to": "missing", "canon": "test", "mechanism": "door", "verification": "unverified", "availability": "rare"}
  ],
  "entities": [ {"id": "e1", "canon": "test", "verification": "unverified", "habitat": ["0"]} ]
})";
}

TEST_CASE("Lore loader parses records and validator finds broken references")
{
    FLoreDatabase Db;
    std::vector<FLoreIssue> Issues;
    REQUIRE(LoadLoreJson(SampleLore, Db, Issues));
    CHECK(Issues.empty());
    CHECK(Db.Levels.size() == 2);
    CHECK(Db.Transitions.size() == 2);
    CHECK(Db.Transitions[1].Availability == EAvailability::Rare);
    CHECK(Db.Levels[0].Verification == EVerification::Primary);
    REQUIRE(Db.Canons.size() == 1);
    CHECK(Db.Canons[0].Summary == "Short line for the menu.");

    ValidateLore(Db, Issues);
    auto Has = [&](const char* Fragment)
    {
        for (const FLoreIssue& I : Issues)
            if (I.Message.find(Fragment) != std::string::npos) return true;
        return false;
    };
    CHECK(Has("references entity 'ghost'"));
    CHECK(Has("marked secondary but lists no sources"));
    CHECK(Has("destination level not documented"));
    CHECK(!Has("level '0' (test): references"));
}

TEST_CASE("Lore loader rejects records without a verification tier")
{
    FLoreDatabase Db;
    std::vector<FLoreIssue> Issues;
    CHECK(!LoadLoreJson(R"({"levels":[{"id":"1","canon":"c"}]})", Db, Issues));
    CHECK(!Issues.empty());
}
