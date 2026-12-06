#!/usr/bin/env python3
"""Write AriKit's wire types and calls from ito-core's protocol, protocol/openapi.json.

    tools/wire.py            write AriKit/Sources/AriKit/Wire/Generated.swift
    tools/wire.py --check    fail unless the file matches the protocol

Every schema becomes a Swift type in `Wire`: an object a struct, a string enum an open struct that
keeps values it doesn't know, a union on a discriminator an enum with a case for each and one for
the unknown. Every operation becomes a typed call on `Ito`. Standard library only.
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path

root = Path(__file__).resolve().parents[1]
spec_path = root / "protocol" / "openapi.json"
out_path = root / "AriKit" / "Sources" / "AriKit" / "Wire" / "Generated.swift"

keywords = {
    "associatedtype", "class", "deinit", "enum", "extension", "fileprivate", "func", "import",
    "init", "inout", "internal", "let", "open", "operator", "private", "protocol", "public",
    "rethrows", "static", "struct", "subscript", "typealias", "var", "break", "case", "continue",
    "default", "defer", "do", "else", "fallthrough", "for", "guard", "if", "in", "repeat",
    "return", "switch", "where", "while", "as", "catch", "false", "is", "nil", "super", "self",
    "Self", "throw", "throws", "true", "try", "Type", "Any", "some", "any",
}
# Why: names the protocol gives that Swift or Foundation already use for something else.
special = {"Moment": "Date", "Day": "Day", "JsonValue": "JSONValue"}
pass_through = set(special)


def camel(name: str, upper: bool = False) -> str:
    parts = [p for p in re.split(r"[^A-Za-z0-9]+", name) if p]
    if not parts:
        return "value"
    text = parts[0].lower() + "".join(p[:1].upper() + p[1:] for p in parts[1:])
    if upper:
        text = text[:1].upper() + text[1:]
    if text[0].isdigit():
        text = "_" + text
    return text


def ident(name: str) -> str:
    return f"`{name}`" if name in keywords else name


def doc(text: str | None, indent: str) -> list[str]:
    if not text:
        return []
    lines = text.strip().splitlines()
    return [f"{indent}/// {line}".rstrip() for line in lines]


def ref_name(ref: str) -> str:
    return ref.rsplit("/", 1)[-1]


class Generator:
    def __init__(self, spec: dict) -> None:
        self.spec = spec
        self.schemas: dict[str, dict] = spec["components"]["schemas"]
        self.out: list[str] = []

    # Types -----------------------------------------------------------------------------------

    def named(self, name: str) -> str:
        return special.get(name, f"Wire.{name}")

    def type_of(self, schema: dict) -> tuple[str, bool]:
        """The Swift type for a schema, and whether it may be null."""
        if "$ref" in schema:
            return self.named(ref_name(schema["$ref"])), False
        if "anyOf" in schema or "oneOf" in schema:
            options = schema.get("anyOf") or schema.get("oneOf") or []
            real = [o for o in options if o.get("type") != "null"]
            nullable = len(real) < len(options)
            if len(real) == 1:
                inner, _ = self.type_of(real[0])
                return inner, nullable
            return "JSONValue", nullable
        if "const" in schema:
            # Why: a constant is its type's only value; a `true` that's all a field takes is a Bool.
            return ("Bool" if isinstance(schema["const"], bool) else "String"), False
        kind = schema.get("type")
        if kind == "string":
            return {"date": "Day", "date-time": "Date"}.get(schema.get("format", ""), "String"), False
        if kind == "integer":
            return "Int", False
        if kind == "number":
            return "Double", False
        if kind == "boolean":
            return "Bool", False
        if kind == "array":
            inner, _ = self.type_of(schema.get("items", {}))
            return f"[{inner}]", False
        if kind == "object" and "additionalProperties" in schema:
            extra = schema["additionalProperties"]
            inner, _ = self.type_of(extra if isinstance(extra, dict) else {})
            return f"[String: {inner}]", False
        return "JSONValue", False

    def literal(self, value: object, swift: str) -> str:
        aliased = self.schemas.get(swift.removeprefix("Wire."), {})
        if swift.startswith("Wire.") and aliased.get("type") in {"string", "integer", "number", "boolean"} and "enum" not in aliased:
            swift, _ = self.type_of(aliased)
        if value is None:
            return "nil"
        if isinstance(value, bool):
            return "true" if value else "false"
        if isinstance(value, (int, float)):
            return json.dumps(value)
        if isinstance(value, str):
            text = json.dumps(value)
            if swift in {"String", "Day"} or swift.startswith("["):
                return text if swift == "String" else f"Day(rawValue: {text})"
            return f"{swift}(rawValue: {text})"
        if isinstance(value, list):
            return "[]"
        if isinstance(value, dict):
            target = swift.removeprefix("Wire.")
            schema = self.schemas.get(target)
            if schema is None or "properties" not in schema:
                return "[:]"
            given = []
            for key, prop in schema["properties"].items():
                if key in value:
                    inner, _ = self.type_of(prop)
                    given.append(f"{ident(camel(key))}: {self.literal(value[key], inner)}")
            return f"{swift}({', '.join(given)})"
        return "nil"

    def emit_struct(self, name: str, schema: dict) -> None:
        props: dict[str, dict] = schema.get("properties", {})
        required = set(schema.get("required", []))
        fields = []
        for key, prop in props.items():
            swift, nullable = self.type_of(prop)
            default = prop.get("default", prop.get("const"))
            has_default = "default" in prop or "const" in prop
            optional = nullable or (key not in required and (not has_default or default is None))
            fields.append(
                {
                    "key": key,
                    "name": ident(camel(key)),
                    "plain": camel(key),
                    "swift": swift,
                    "optional": optional,
                    "default": None if optional else (self.literal(default, swift) if has_default else None),
                    "doc": prop.get("description"),
                }
            )
        o = self.out
        o += doc(schema.get("description"), "    ")
        o.append(f"    public struct {name}: Codable, Hashable, Sendable {{")
        for f in fields:
            o += doc(f["doc"], "        ")
            shown = f["swift"] + ("?" if f["optional"] else "")
            o.append(f"        public var {f['name']}: {shown}")
        if fields:
            o.append("")
            o.append("        enum CodingKeys: String, CodingKey {")
            for f in fields:
                o.append(f"            case {f['name']} = {json.dumps(f['key'])}")
            o.append("        }")
        o.append("")
        params = []
        for f in fields:
            shown = f["swift"] + ("?" if f["optional"] else "")
            if f["optional"]:
                params.append(f"{f['name']}: {shown} = nil")
            elif f["default"] is not None:
                params.append(f"{f['name']}: {shown} = {f['default']}")
            else:
                params.append(f"{f['name']}: {shown}")
        o.append(f"        public init({', '.join(params)}) {{")
        for f in fields:
            o.append(f"            self.{f['plain']} = {f['name']}")
        o.append("        }")
        if fields:
            o.append("")
            o.append("        public init(from decoder: any Decoder) throws {")
            o.append("            let c = try decoder.container(keyedBy: CodingKeys.self)")
            for f in fields:
                key = f"forKey: .{f['plain']}"
                if f["optional"]:
                    o.append(f"            self.{f['plain']} = try c.decodeIfPresent({f['swift']}.self, {key})")
                elif f["default"] is not None:
                    o.append(
                        f"            self.{f['plain']} = try c.decodeIfPresent({f['swift']}.self, {key}) ?? {f['default']}"
                    )
                else:
                    o.append(f"            self.{f['plain']} = try c.decode({f['swift']}.self, {key})")
            o.append("        }")
        o.append("    }")
        o.append("")

    def emit_enum(self, name: str, schema: dict) -> None:
        o = self.out
        o += doc(schema.get("description"), "    ")
        o.append(
            f"    public struct {name}: RawRepresentable, Codable, Hashable, Sendable, CaseIterable {{"
        )
        o.append("        public let rawValue: String")
        o.append("        public init(rawValue: String) { self.rawValue = rawValue }")
        cases = []
        for value in schema["enum"]:
            case = ident(camel(str(value)))
            cases.append(case)
            o.append(f"        public static let {case} = {name}(rawValue: {json.dumps(str(value))})")
        o.append(f"        public static let allCases: [{name}] = [{', '.join('.' + c for c in cases)}]")
        o.append("    }")
        o.append("")

    def emit_union(self, name: str, schema: dict) -> None:
        disc = schema["discriminator"]
        key = disc["propertyName"]
        mapping: dict[str, str] = disc.get("mapping") or {}
        if not mapping:
            for option in schema["oneOf"]:
                target = self.schemas[ref_name(option["$ref"])]
                mapping[target["properties"][key]["const"]] = option["$ref"]
        o = self.out
        o += doc(schema.get("description"), "    ")
        o.append(f"    public enum {name}: Codable, Hashable, Sendable {{")
        cases = []
        for value, ref in mapping.items():
            case = ident(camel(value))
            cases.append((value, case, ref_name(ref)))
            o.append(f"        case {case}(Wire.{ref_name(ref)})")
        o.append(f"        /// A `{key}` this app doesn't know yet, kept so nothing fails to decode.")
        o.append("        case unknown(String)")
        o.append("")
        o.append("        private enum Discriminator: String, CodingKey {")
        o.append(f"            case value = {json.dumps(key)}")
        o.append("        }")
        o.append("")
        o.append("        public init(from decoder: any Decoder) throws {")
        o.append("            let c = try decoder.container(keyedBy: Discriminator.self)")
        o.append("            let value = try c.decode(String.self, forKey: .value)")
        o.append("            switch value {")
        for value, case, target in cases:
            o.append(f"            case {json.dumps(value)}: self = .{case.strip('`')}(try Wire.{target}(from: decoder))")
        o.append("            default: self = .unknown(value)")
        o.append("            }")
        o.append("        }")
        o.append("")
        o.append("        public func encode(to encoder: any Encoder) throws {")
        o.append("            switch self {")
        for _, case, _ in cases:
            o.append(f"            case .{case.strip('`')}(let value): try value.encode(to: encoder)")
        o.append("            case .unknown(let value):")
        o.append("                var c = encoder.container(keyedBy: Discriminator.self)")
        o.append("                try c.encode(value, forKey: .value)")
        o.append("            }")
        o.append("        }")
        o.append("    }")
        o.append("")

    # Calls -----------------------------------------------------------------------------------

    def query_value(self, swift: str, name: str) -> str:
        if swift == "String":
            return name
        if swift in {"Int", "Double", "Bool"}:
            return f"String({name})"
        if swift == "Day":
            return f"{name}.rawValue"
        if swift == "Date":
            return f"Wire.moment({name})"
        if swift.startswith("Wire."):
            return f"{name}.rawValue"
        return f"String(describing: {name})"

    def emit_call(self, path: str, method: str, op: dict) -> None:
        name = camel(op["operationId"])
        if name == "followChanges":
            return
        params = op.get("parameters", [])
        args, path_code, query = [], path, []
        for p in params:
            swift, nullable = self.type_of(p.get("schema", {}))
            arg = ident(camel(p["name"]))
            plain = camel(p["name"])
            optional = nullable or not p.get("required", False)
            if p["in"] == "path":
                args.append(f"{arg}: {swift}")
                shown = plain if swift == "String" else f"{plain}.rawValue" if swift == "Day" else f"String({plain})"
                path_code = path_code.replace("{" + p["name"] + "}", f"\\(Wire.segment({shown}))")
            elif p["in"] == "query":
                args.append(f"{arg}: {swift}{'?' if optional else ''}{' = nil' if optional else ''}")
                value = self.query_value(swift, "$0" if optional else plain)
                query.append(
                    f'("{p["name"]}", {plain}.map {{ {value} }})' if optional else f'("{p["name"]}", {value})'
                )
        body = op.get("requestBody", {}).get("content", {})
        body_code = "nil"
        content_type = '"application/json"'
        if "application/json" in body:
            swift, _ = self.type_of(body["application/json"]["schema"])
            args.insert(0, f"_ body: {swift}")
            body_code = "try Wire.encode(body)"
        elif body:
            args.insert(0, "_ body: Data, type: String")
            body_code = "body"
            content_type = "type"
        ok = {k: v for k, v in op["responses"].items() if k.startswith("2")}
        result = "Void"
        for status, answer in sorted(ok.items()):
            content = answer.get("content", {})
            if "application/json" in content:
                swift, nullable = self.type_of(content["application/json"].get("schema", {}))
                result = swift + ("?" if nullable else "")
            elif content or (method == "get" and status != "204"):
                result = "Data"
        o = self.out
        o += doc(op.get("description") or op.get("summary"), "    ")
        signature = ", ".join(args)
        o.append(f"    public func {name}({signature}) async throws(ItoProblem) -> {result} {{")
        query_code = f"[{', '.join(query)}]" if query else "[]"
        call = (
            f'try await send("{method.upper()}", "{path_code}", query: {query_code}, '
            f"body: {body_code}, type: {content_type})"
        )
        if result == "Void":
            o.append(f"        _ = {call}")
        elif result == "Data":
            o.append(f"        return {call}")
        else:
            o.append(f"        return try await Wire.decode({result}.self, from: {call})")
        o.append("    }")
        o.append("")

    # The file --------------------------------------------------------------------------------

    def run(self) -> str:
        o = self.out
        o.append("// Generated by tools/wire.py from protocol/openapi.json: don't edit. Run tools/wire.py")
        o.append("// after .github/scripts/sync-protocol moves the pin.")
        o.append("")
        o.append("import Foundation")
        o.append("")
        o.append("extension Wire {")
        for name in sorted(self.schemas):
            if name in pass_through:
                continue
            schema = self.schemas[name]
            if "discriminator" in schema and "oneOf" in schema:
                self.emit_union(name, schema)
            elif "enum" in schema:
                self.emit_enum(name, schema)
            elif "properties" in schema:
                self.emit_struct(name, schema)
            elif schema.get("type") in {"string", "integer", "number", "boolean"}:
                swift, _ = self.type_of(schema)
                o += doc(schema.get("description"), "    ")
                o.append(f"    public typealias {name} = {swift}")
                o.append("")
        if o[-1] == "":
            o.pop()
        o.append("}")
        o.append("")
        o.append("extension Wire {")
        o.append("    /// Each operation's answer type, by its method and path template, for tests.")
        o.append("    static let answerTypes: [String: any (Decodable & Sendable).Type] = [")
        for path, ops in self.spec["paths"].items():
            for method in ("get", "post", "put", "patch", "delete"):
                op = ops.get(method)
                if op is None:
                    continue
                for status, answer in sorted(op["responses"].items()):
                    content = answer.get("content", {}).get("application/json")
                    if status.startswith("2") and content and content.get("schema"):
                        swift, _ = self.type_of(content["schema"])
                        o.append(f'        "{method.upper()} {path}": {swift}.self,')
                        break
        o.append("    ]")
        o.append("}")
        o.append("")
        o.append("extension Ito {")
        for path, ops in self.spec["paths"].items():
            for method in ("get", "post", "put", "patch", "delete"):
                if method in ops:
                    self.emit_call(path, method, ops[method])
        if o[-1] == "":
            o.pop()
        o.append("}")
        return "\n".join(o) + "\n"


def main() -> int:
    spec = json.loads(spec_path.read_text())
    text = Generator(spec).run()
    formatted = subprocess.run(
        ["swift", "format", "format", "--assume-filename", str(out_path)],
        input=text,
        capture_output=True,
        text=True,
        check=False,
    )
    if formatted.returncode == 0:
        text = formatted.stdout
    if "--check" in sys.argv[1:]:
        if not out_path.exists() or out_path.read_text() != text:
            print("Wire/Generated.swift is out of date: run tools/wire.py.", file=sys.stderr)
            return 1
        return 0
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(text)
    print(f"Wrote {out_path.relative_to(root)}.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
