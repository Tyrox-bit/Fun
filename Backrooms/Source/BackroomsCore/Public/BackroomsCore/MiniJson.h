// Minimal strict JSON reader (RFC 8259 subset: no comments, no trailing commas).
// Exists so that the lore database is parsed by exactly the same code in the game,
// in the editor, in unit tests and in the CI validator.
#pragma once

#include "BackroomsCore/CoreDefines.h"

#include <string>
#include <string_view>
#include <vector>

namespace br::json
{
    enum class EType { Null, Bool, Number, String, Array, Object };

    struct FValue
    {
        EType Type = EType::Null;
        bool Bool = false;
        /** Numbers are kept as their source text: identifiers such as 9223372036854775807 must not lose precision. */
        std::string Text;
        std::vector<FValue> Items;
        // Object members in insertion order. Two parallel vectors instead of vector<pair<string, FValue>>:
        // std::vector of an incomplete type is only guaranteed to work for the element type itself (C++17).
        std::vector<std::string> Keys;
        std::vector<FValue> Values;

        bool IsObject() const { return Type == EType::Object; }
        bool IsArray() const { return Type == EType::Array; }
        bool IsString() const { return Type == EType::String; }

        /** Returns nullptr if missing or not an object. */
        BACKROOMSCORE_API const FValue* Find(std::string_view Key) const;
        BACKROOMSCORE_API std::string GetString(std::string_view Key, const std::string& Default = {}) const;
        BACKROOMSCORE_API bool GetBool(std::string_view Key, bool Default = false) const;
        BACKROOMSCORE_API int64 GetInt(std::string_view Key, int64 Default = 0) const;
        BACKROOMSCORE_API std::vector<std::string> GetStringArray(std::string_view Key) const;
    };

    struct FParseResult
    {
        bool bOk = false;
        FValue Root;
        std::string Error; // "line:column: message"
    };

    BACKROOMSCORE_API FParseResult Parse(std::string_view Text);
}
