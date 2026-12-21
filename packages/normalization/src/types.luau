--- A Unicode Normalization Form: canonical composition (NFC), canonical decomposition (NFD), compatibility composition
--- (NFKC) or compatibility decomposition (NFKD).
export type Form = "NFC" | "NFD" | "NFKC" | "NFKD"

--- The answer of a quick check: the text is normalized, it is not, or only normalizing it can tell.
export type QuickCheck = "yes" | "no" | "maybe"

return nil
