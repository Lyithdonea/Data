-- Edit featherColor to use any key in colors; false disables feathers for that bird.
-- Colors map to generic STAT record IDs. Height is only an impact-position fallback.
return {
    colors = {
        ash_white = "az_fx_feathers_ash_white",
        charcoal_amber = "az_fx_feathers_charcoal_amber",
        gold_ochre = "az_fx_feathers_gold_ochre",
        green_scarlet = "az_fx_feathers_green_scarlet",
        indigo_magenta = "az_fx_feathers_indigo_magenta",
        lime_teal = "az_fx_feathers_lime_teal",
        slate_coral = "az_fx_feathers_slate_coral",
        tan_brown = "az_fx_feathers_tan_brown",
        umber_cream = "az_fx_feathers_umber_cream",
        umber_crimson = "az_fx_feathers_umber_crimson",
    },
    birds = {
        az_amb_goldfinch01 = { featherColor = "umber_crimson", height = 40 },
        az_amb_goldfinch02 = { featherColor = "gold_ochre", height = 40 },
        az_amb_kolibri01 = { featherColor = "indigo_magenta", height = 27 },
        az_amb_kolibri02 = { featherColor = "green_scarlet", height = 27 },
        az_amb_kolibri03 = { featherColor = "lime_teal", height = 27 },
        az_amb_parrot = { featherColor = "slate_coral", height = 63 },
        az_amb_seagull = { featherColor = "ash_white", height = 25 },
        az_amb_sparrow01 = { featherColor = "umber_cream", height = 40 },
        az_amb_sparrow02 = { featherColor = "tan_brown", height = 40 },
        az_amb_tukan = { featherColor = "charcoal_amber", height = 78 },
        az_crea_parrot = { featherColor = "slate_coral", height = 63 },
        az_crea_tukan = { featherColor = "charcoal_amber", height = 78 },
    },
}
