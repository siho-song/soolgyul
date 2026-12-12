// The help texts as the database held them when they left the dictionary
// files (dictionary_help_shown): tests read them here in place of the table.
import { useHelpTexts } from "../_shared/record_reading/dictionary/help_texts.ts";
import texts from "./fixtures/dictionary_help.json" with { type: "json" };

useHelpTexts(texts as Record<string, string>);
