"""Write constraints shared by newly created and restored local catalogs."""

from tools.catalog.normalization.abv import ABV_MAX
from tools.catalog.sensory.level_source_grades import LEVELS


def install(db):
    # Updates of unrelated columns must still work on historical bottles awaiting review.
    axes = ",".join(repr(axis) for axis in LEVELS)
    checks = [
        (
            "strength",
            "item",
            "abv_percent,abv_min_percent,abv_max_percent",
            f"new.abv_percent>{ABV_MAX} or new.abv_max_percent>{ABV_MAX}",
        ),
        (
            "measurement",
            "item",
            "age_statement_years,rice_polishing_percent,category,vintage_year",
            """
         new.age_statement_years not between 1 and 100
         or new.age_statement_years <> cast(new.age_statement_years as integer)
         or new.vintage_year not between 1900 and cast(strftime('%Y','now','+9 hours') as integer)
         or (new.rice_polishing_percent is not null and
             (new.category<>'sake' or new.rice_polishing_percent<=0 or new.rice_polishing_percent>100
              or round(new.rice_polishing_percent,1)<>new.rice_polishing_percent))""",
        ),
        (
            "price",
            "item",
            "suggested_price_year,suggested_price_won",
            """
         (new.suggested_price_won is null)<>(new.suggested_price_year is null)
         or new.suggested_price_won>2147483647 or new.suggested_price_year not between 2000 and 2100""",
        ),
        (
            "temperature",
            "item",
            "serving_temp_low_c,serving_temp_high_c",
            """
         (new.serving_temp_low_c is null)<>(new.serving_temp_high_c is null)
         or new.serving_temp_low_c < -5 or new.serving_temp_low_c>new.serving_temp_high_c
         or new.serving_temp_high_c>30""",
        ),
        (
            "grapes",
            "item",
            "category,grape_variety_keys,grape_shares",
            """
         (new.category<>'wine' and (json_array_length(new.grape_variety_keys)>0 or exists(select 1 from json_each(new.grape_shares))))
         or exists(select 1 from json_each(new.grape_variety_keys) where type<>'text' or trim(value)='')
         or exists(select 1 from json_each(new.grape_variety_keys) group by value having count(*)>1)
         or exists(select 1 from json_each(new.grape_shares) group by key having count(*)>1)
         or exists(select 1 from json_each(new.grape_shares) s where
            not exists(select 1 from json_each(new.grape_variety_keys) g where g.value=s.key)
            or case s.type
               when 'integer' then s.value<=0 or s.value>100
               when 'real' then s.value<=0 or s.value>100
               when 'array' then json_array_length(s.value)<>2
                 or json_type(s.value,'$[0]') not in ('integer','real')
                 or json_type(s.value,'$[1]') not in ('integer','real')
                 or s.value->>0<=0 or s.value->>1>100 or s.value->>0>s.value->>1
               else 1 end)
         or (select sum(case type when 'array' then value->>0 else value end)
             from json_each(new.grape_shares))>100.000000001
         or (select count(*)<json_array_length(new.grape_variety_keys) and
                   sum(case type when 'array' then value->>0 else value end)>=99.999999999
             from json_each(new.grape_shares))""",
        ),
        (
            "sources",
            "tasting",
            "display_level_estimates,level_sources",
            f"""
         exists(select 1 from json_each(new.display_level_estimates)
            where key not in ({axes}) or type<>'integer' or value not between 1 and 5)
         or exists(select 1 from json_each(new.level_sources) where key not in ({axes}) or type<>'integer' or value<>1)
         or exists(select 1 from json_each(new.display_level_estimates) group by key having count(*)>1)
         or exists(select 1 from json_each(new.level_sources) group by key having count(*)>1)""",
        ),
    ]
    for name, table, columns, violation in checks:
        for operation in ("insert", "update of " + columns):
            db.execute(f"""create trigger if not exists guard_{name}_{operation.split()[0]}
                      before {operation} on {table} when {violation}
                      begin select raise(abort,'invalid {name}'); end""")
