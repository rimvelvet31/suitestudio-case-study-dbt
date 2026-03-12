{% macro generate_schema_name(custom_schema_name, node) -%}

    {%- set default_schema = target.schema -%}
    
    {# If a custom schema is provided in the model's config, use it directly #}
    {%- if custom_schema_name is not none -%}

        {{ custom_schema_name | trim }}

    {# Otherwise, fall back to the default schema defined in your profiles.yml #}
    {%- else -%}
        {{ default_schema }}
    {%- endif -%}

{%- endmacro %}