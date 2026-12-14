// Reconstroi RobloxUnix.rbxlx a partir de src/ (Node 18+ ou Bun)
const fs = require("fs");
const path = require("path");

const root = path.join(__dirname, "..");
const read = (p) => fs.readFileSync(path.join(root, p));
const core = read("src/RV32.lua").toString("utf8");
const term = read("src/Terminal.lua").toString("utf8");
const rom = read("src/rom.bin").toString("base64");
const dtb = read("src/dtb.bin").toString("base64");

const services = ["Workspace","Players","Lighting","ReplicatedFirst","ReplicatedStorage","ServerScriptService","ServerStorage","StarterGui","StarterPack","SoundService"];
const out = [];
out.push('<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">');
let ref = 100;
for (const s of services) {
  out.push('  <Item class="' + s + '" referent="RBX' + (ref++) + '">');
  out.push('    <Properties><string name="Name">' + s + '</string></Properties>');
  out.push('  </Item>');
}
const a = ref++, b = ref++;
out.push('  <Item class="StarterPlayer" referent="RBX' + a + '">');
out.push('    <Properties><string name="Name">StarterPlayer</string></Properties>');
out.push('    <Item class="StarterPlayerScripts" referent="RBX' + b + '">');
out.push('      <Properties><string name="Name">StarterPlayerScripts</string></Properties>');
out.push('      <Item class="ModuleScript" referent="RBX' + (ref++) + '">');
out.push('        <Properties><string name="Name">RV32</string><ProtectedString name="Source"><![CDATA[' + core + ']]></ProtectedString></Properties>');
out.push('      </Item>');
out.push('      <Item class="LocalScript" referent="RBX' + (ref++) + '">');
out.push('        <Properties><string name="Name">Terminal</string><ProtectedString name="Source"><![CDATA[' + term + ']]></ProtectedString></Properties>');
out.push('      </Item>');
out.push('      <Item class="StringValue" referent="RBX' + (ref++) + '">');
out.push('        <Properties><string name="Name">LinROM</string><string name="Value">' + rom + '</string></Properties>');
out.push('      </Item>');
out.push('      <Item class="StringValue" referent="RBX' + (ref++) + '">');
out.push('        <Properties><string name="Name">LinDTB</string><string name="Value">' + dtb + '</string></Properties>');
out.push('      </Item>');
out.push('    </Item>');
out.push('  </Item>');
out.push('</roblox>');
fs.writeFileSync(path.join(root, "RobloxUnix.rbxlx"), out.join("\n"));
console.log("RobloxUnix.rbxlx gerado.");
