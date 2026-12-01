local Core = _G.EasySanaluneCore or {}
_G.EasySanaluneCore = Core

Core.VERSION = GetAddOnMetadata and GetAddOnMetadata("EasySanalune", "Version") or "3.0.8"
Core.NETWORK_VERSION = 32

Core.Text = Core.Text or {}
local Text = Core.Text

function Text.utf8_prefix(text, limit)
  local cut = math.min(#text, limit)
  while cut > 0 do
    local byte = text:byte(cut + 1)
    if not byte or byte < 128 or byte >= 192 then break end
    cut = cut - 1
  end
  return text:sub(1, cut)
end

local ACCENT_MAP = {
  ["à"] = "a", ["á"] = "a", ["â"] = "a", ["ã"] = "a", ["ä"] = "a", ["å"] = "a",
  ["ç"] = "c",
  ["è"] = "e", ["é"] = "e", ["ê"] = "e", ["ë"] = "e",
  ["ì"] = "i", ["í"] = "i", ["î"] = "i", ["ï"] = "i",
  ["ñ"] = "n",
  ["ò"] = "o", ["ó"] = "o", ["ô"] = "o", ["õ"] = "o", ["ö"] = "o", ["ø"] = "o",
  ["ù"] = "u", ["ú"] = "u", ["û"] = "u", ["ü"] = "u",
  ["ý"] = "y", ["ÿ"] = "y",
  ["œ"] = "oe", ["æ"] = "ae",
  ["À"] = "a", ["Á"] = "a", ["Â"] = "a", ["Ã"] = "a", ["Ä"] = "a", ["Å"] = "a",
  ["Ç"] = "c", ["È"] = "e", ["É"] = "e", ["Ê"] = "e", ["Ë"] = "e",
  ["Ì"] = "i", ["Í"] = "i", ["Î"] = "i", ["Ï"] = "i", ["Ñ"] = "n",
  ["Ò"] = "o", ["Ó"] = "o", ["Ô"] = "o", ["Õ"] = "o", ["Ö"] = "o", ["Ø"] = "o",
  ["Ù"] = "u", ["Ú"] = "u", ["Û"] = "u", ["Ü"] = "u", ["Ý"] = "y", ["Ÿ"] = "y",
  ["Œ"] = "oe", ["Æ"] = "ae",
}

function Text.trim(value)
  local raw = tostring(value or "")
  raw = string.gsub(raw, "^%s+", "")
  raw = string.gsub(raw, "%s+$", "")
  return raw
end

function Text.sanitize_single_line(value)
  local raw = tostring(value or "")
  return string.gsub(raw, "[\r\n]", " ")
end

function Text.sanitize_pipe(value)
  return string.gsub(tostring(value or ""), "|", "/")
end

function Text.fold_accents(value)
  local out = tostring(value or "")
  for from, to in pairs(ACCENT_MAP) do
    out = string.gsub(out, from, to)
  end
  -- Lua 5.1 traite les octets séparément. Remplacer les accents avant de convertir l’ASCII en minuscules.
  return (out:gsub("[A-Z]", string.lower))
end

function Text.normalize_name(value)
  local raw = Text.fold_accents(Text.trim(value))
  raw = string.gsub(raw, "[^%w%s]", "")
  raw = string.gsub(raw, "%s+", " ")
  return Text.trim(raw)
end

function Text.player_name_key(value)
  local raw = Text.trim(value)
  if raw == "" then
    return ""
  end
  local short = string.match(raw, "^([^%-]+)") or raw
  short = string.gsub(short, "%s+", "")
  return Text.fold_accents(short)
end

function Text.player_names_equal(a, b)
  local ka = Text.player_name_key(a)
  local kb = Text.player_name_key(b)
  return ka ~= "" and kb ~= "" and ka == kb
end
