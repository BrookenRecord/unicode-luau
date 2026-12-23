const normalize = require("@self/normalize")
const types = require("@self/types")

export type Form = types.Form
export type QuickCheck = types.QuickCheck

const FORMS = normalize.FORMS
const NFC = FORMS.NFC
const NFD = FORMS.NFD
const NFKC = FORMS.NFKC
const NFKD = FORMS.NFKD

const function formInfo(form: Form): normalize.FormInfo
	const info = FORMS[form]
	if info then
		return info
	end
	error(`form must be "NFC", "NFD", "NFKC" or "NFKD"; got {tostring(form)}`, 3)
end

const api = {}

--- The text in Normalization Form C: canonical decomposition, then canonical composition. Returns the text itself
--- when it is already in NFC. Errors on invalid UTF-8.
function api.nfc(text: string): string
	return normalize.normalize(text, NFC)
end

--- The text in Normalization Form D: canonical decomposition.
function api.nfd(text: string): string
	return normalize.normalize(text, NFD)
end

--- The text in Normalization Form KC: compatibility decomposition, then canonical composition.
function api.nfkc(text: string): string
	return normalize.normalize(text, NFKC)
end

--- The text in Normalization Form KD: compatibility decomposition.
function api.nfkd(text: string): string
	return normalize.normalize(text, NFKD)
end

--- The text in the form.
function api.normalize(text: string, form: Form): string
	return normalize.normalize(text, formInfo(form))
end

--- Whether the text is in the form. Runs the quick check, and normalizes only when that cannot tell.
function api.isNormalized(text: string, form: Form): boolean
	const info = formInfo(form)
	const answer = normalize.quickCheck(text, info)
	if answer == "maybe" then
		return normalize.normalize(text, info) == text
	end
	return answer == "yes"
end

--- The quick check of UAX #15, section 9: `"yes"` when the text is in the form, `"no"` when it is not, and `"maybe"`
--- when only normalizing it can tell. It answers `"maybe"` only for NFC and NFKC.
function api.quickCheck(text: string, form: Form): QuickCheck
	return normalize.quickCheck(text, formInfo(form))
end

--- The Canonical_Combining_Class of a code point: 0 for starters, and from 1 to 254 for combining marks.
function api.canonicalCombiningClass(codepoint: number): number
	return normalize.canonicalCombiningClass(codepoint)
end

return table.freeze(api)
