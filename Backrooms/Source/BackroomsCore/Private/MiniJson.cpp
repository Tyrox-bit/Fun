#include "BackroomsCore/MiniJson.h"

namespace br::json
{
    const FValue* FValue::Find(std::string_view Key) const
    {
        if (Type != EType::Object)
        {
            return nullptr;
        }
        for (std::size_t I = 0; I < Keys.size(); ++I)
        {
            if (Keys[I] == Key)
            {
                return &Values[I];
            }
        }
        return nullptr;
    }

    std::string FValue::GetString(std::string_view Key, const std::string& Default) const
    {
        const FValue* V = Find(Key);
        return (V && V->Type == EType::String) ? V->Text : Default;
    }

    bool FValue::GetBool(std::string_view Key, bool Default) const
    {
        const FValue* V = Find(Key);
        return (V && V->Type == EType::Bool) ? V->Bool : Default;
    }

    int64 FValue::GetInt(std::string_view Key, int64 Default) const
    {
        const FValue* V = Find(Key);
        if (!V || V->Type != EType::Number || V->Text.empty())
        {
            return Default;
        }
        int64 Result = 0;
        bool bNegative = false;
        std::size_t I = 0;
        if (V->Text[0] == '-')
        {
            bNegative = true;
            I = 1;
        }
        for (; I < V->Text.size(); ++I)
        {
            const char C = V->Text[I];
            if (C < '0' || C > '9')
            {
                return Default; // fractional / exponent numbers are not integers
            }
            Result = Result * 10 + (C - '0');
        }
        return bNegative ? -Result : Result;
    }

    std::vector<std::string> FValue::GetStringArray(std::string_view Key) const
    {
        std::vector<std::string> Out;
        const FValue* V = Find(Key);
        if (V && V->Type == EType::Array)
        {
            for (const FValue& Item : V->Items)
            {
                if (Item.Type == EType::String)
                {
                    Out.push_back(Item.Text);
                }
            }
        }
        return Out;
    }

    namespace
    {
        class FParser
        {
        public:
            explicit FParser(std::string_view InText) : Text(InText) {}

            bool ParseDocument(FValue& Out)
            {
                SkipWs();
                if (!ParseValue(Out, 0))
                {
                    return false;
                }
                SkipWs();
                if (Pos != Text.size())
                {
                    return Fail("unexpected trailing characters");
                }
                return true;
            }

            std::string Error;

        private:
            std::string_view Text;
            std::size_t Pos = 0;

            bool Fail(const char* Message)
            {
                int Line = 1, Col = 1;
                for (std::size_t I = 0; I < Pos && I < Text.size(); ++I)
                {
                    if (Text[I] == '\n') { ++Line; Col = 1; }
                    else { ++Col; }
                }
                Error = std::to_string(Line) + ":" + std::to_string(Col) + ": " + Message;
                return false;
            }

            void SkipWs()
            {
                while (Pos < Text.size() && (Text[Pos] == ' ' || Text[Pos] == '\t' || Text[Pos] == '\n' || Text[Pos] == '\r'))
                {
                    ++Pos;
                }
            }

            bool Consume(std::string_view Literal)
            {
                if (Text.substr(Pos, Literal.size()) == Literal)
                {
                    Pos += Literal.size();
                    return true;
                }
                return false;
            }

            static void AppendUtf8(std::string& S, uint32 Cp)
            {
                if (Cp < 0x80) { S += static_cast<char>(Cp); }
                else if (Cp < 0x800) { S += static_cast<char>(0xC0 | (Cp >> 6)); S += static_cast<char>(0x80 | (Cp & 0x3F)); }
                else if (Cp < 0x10000)
                {
                    S += static_cast<char>(0xE0 | (Cp >> 12));
                    S += static_cast<char>(0x80 | ((Cp >> 6) & 0x3F));
                    S += static_cast<char>(0x80 | (Cp & 0x3F));
                }
                else
                {
                    S += static_cast<char>(0xF0 | (Cp >> 18));
                    S += static_cast<char>(0x80 | ((Cp >> 12) & 0x3F));
                    S += static_cast<char>(0x80 | ((Cp >> 6) & 0x3F));
                    S += static_cast<char>(0x80 | (Cp & 0x3F));
                }
            }

            bool ParseHex4(uint32& Out)
            {
                if (Pos + 4 > Text.size())
                {
                    return Fail("truncated \\u escape");
                }
                Out = 0;
                for (int I = 0; I < 4; ++I)
                {
                    const char C = Text[Pos++];
                    Out <<= 4;
                    if (C >= '0' && C <= '9') Out |= static_cast<uint32>(C - '0');
                    else if (C >= 'a' && C <= 'f') Out |= static_cast<uint32>(C - 'a' + 10);
                    else if (C >= 'A' && C <= 'F') Out |= static_cast<uint32>(C - 'A' + 10);
                    else return Fail("invalid \\u escape");
                }
                return true;
            }

            bool ParseString(std::string& Out)
            {
                if (!Consume("\""))
                {
                    return Fail("expected string");
                }
                while (Pos < Text.size())
                {
                    const char C = Text[Pos++];
                    if (C == '"')
                    {
                        return true;
                    }
                    if (static_cast<unsigned char>(C) < 0x20)
                    {
                        return Fail("control character in string");
                    }
                    if (C != '\\')
                    {
                        Out += C;
                        continue;
                    }
                    if (Pos >= Text.size())
                    {
                        break;
                    }
                    const char E = Text[Pos++];
                    switch (E)
                    {
                    case '"': Out += '"'; break;
                    case '\\': Out += '\\'; break;
                    case '/': Out += '/'; break;
                    case 'b': Out += '\b'; break;
                    case 'f': Out += '\f'; break;
                    case 'n': Out += '\n'; break;
                    case 'r': Out += '\r'; break;
                    case 't': Out += '\t'; break;
                    case 'u':
                    {
                        uint32 Cp = 0;
                        if (!ParseHex4(Cp)) return false;
                        if (Cp >= 0xD800 && Cp <= 0xDBFF)
                        {
                            uint32 Lo = 0;
                            if (!Consume("\\u") || !ParseHex4(Lo) || Lo < 0xDC00 || Lo > 0xDFFF)
                            {
                                return Fail("invalid surrogate pair");
                            }
                            Cp = 0x10000 + ((Cp - 0xD800) << 10) + (Lo - 0xDC00);
                        }
                        AppendUtf8(Out, Cp);
                        break;
                    }
                    default: return Fail("invalid escape");
                    }
                }
                return Fail("unterminated string");
            }

            bool ParseNumber(FValue& Out)
            {
                const std::size_t Start = Pos;
                if (Pos < Text.size() && Text[Pos] == '-') ++Pos;
                auto Digits = [&]()
                {
                    const std::size_t S = Pos;
                    while (Pos < Text.size() && Text[Pos] >= '0' && Text[Pos] <= '9') ++Pos;
                    return Pos > S;
                };
                if (!Digits()) return Fail("invalid number");
                if (Pos < Text.size() && Text[Pos] == '.') { ++Pos; if (!Digits()) return Fail("invalid fraction"); }
                if (Pos < Text.size() && (Text[Pos] == 'e' || Text[Pos] == 'E'))
                {
                    ++Pos;
                    if (Pos < Text.size() && (Text[Pos] == '+' || Text[Pos] == '-')) ++Pos;
                    if (!Digits()) return Fail("invalid exponent");
                }
                Out.Type = EType::Number;
                Out.Text = std::string(Text.substr(Start, Pos - Start));
                return true;
            }

            bool ParseValue(FValue& Out, int Depth)
            {
                if (Depth > 64)
                {
                    return Fail("nesting too deep");
                }
                SkipWs();
                if (Pos >= Text.size())
                {
                    return Fail("unexpected end of input");
                }
                const char C = Text[Pos];
                if (C == '{')
                {
                    ++Pos;
                    Out.Type = EType::Object;
                    SkipWs();
                    if (Consume("}")) return true;
                    for (;;)
                    {
                        SkipWs();
                        std::string Key;
                        if (!ParseString(Key)) return false;
                        for (const std::string& Existing : Out.Keys)
                        {
                            if (Existing == Key) return Fail("duplicate key");
                        }
                        SkipWs();
                        if (!Consume(":")) return Fail("expected ':'");
                        FValue Child;
                        if (!ParseValue(Child, Depth + 1)) return false;
                        Out.Keys.push_back(std::move(Key));
                        Out.Values.push_back(std::move(Child));
                        SkipWs();
                        if (Consume("}")) return true;
                        if (!Consume(",")) return Fail("expected ',' or '}'");
                    }
                }
                if (C == '[')
                {
                    ++Pos;
                    Out.Type = EType::Array;
                    SkipWs();
                    if (Consume("]")) return true;
                    for (;;)
                    {
                        FValue Child;
                        if (!ParseValue(Child, Depth + 1)) return false;
                        Out.Items.push_back(std::move(Child));
                        SkipWs();
                        if (Consume("]")) return true;
                        if (!Consume(",")) return Fail("expected ',' or ']'");
                    }
                }
                if (C == '"')
                {
                    Out.Type = EType::String;
                    return ParseString(Out.Text);
                }
                if (Consume("true")) { Out.Type = EType::Bool; Out.Bool = true; return true; }
                if (Consume("false")) { Out.Type = EType::Bool; Out.Bool = false; return true; }
                if (Consume("null")) { Out.Type = EType::Null; return true; }
                return ParseNumber(Out);
            }
        };
    }

    FParseResult Parse(std::string_view Text)
    {
        FParseResult Result;
        FParser Parser(Text);
        Result.bOk = Parser.ParseDocument(Result.Root);
        Result.Error = Parser.Error;
        return Result;
    }
}
