"""Materialien. Jeder Eintrag beschreibt das Aussehen fuers Rendering und den GTA-Shader fuer den Export."""
import bpy

# name: (Farbe, Metall, Rauheit, Extras, GTA-Shader, Lackslot, Diffuse-Textur)
SPEC = {
    "paint":      ((.36, .004, .010), .55, .30, {"coat": 1.0, "flake": True}, "vehicle_paint3", 1, "white"),
    "paint_dark": ((.010, .010, .011), .0, .28, {"coat": .6}, "vehicle_paint1", 2, "white"),
    "carbon":     ((.020, .020, .022), .30, .34, {"coat": 1.0, "carbon": True}, "vehicle_mesh", 0, "avarongt_carbon_d"),
    "gloss":      ((.004, .004, .005), .0, .08, {"coat": .5}, "vehicle_mesh", 0, "avarongt_gloss"),
    "plastic":    ((.012, .012, .013), .0, .55, {}, "vehicle_mesh", 0, "avarongt_plastic"),
    "rubber":     ((.006, .006, .006), .0, .75, {}, "vehicle_mesh", 0, "avarongt_plastic"),
    "chrome":     ((.72, .72, .74), 1.0, .20, {}, "vehicle_mesh", 0, "avarongt_metal"),
    "steel":      ((.22, .22, .23), 1.0, .32, {}, "vehicle_mesh", 0, "avarongt_metal"),
    "rim":        ((.012, .012, .014), .75, .26, {"coat": .7}, "vehicle_paint1", 4, "white"),
    "caliper":    ((.80, .36, .008), .0, .28, {"coat": .8}, "vehicle_paint1", 7, "white"),
    "tyre":       ((.011, .011, .011), .0, .78, {}, "vehicle_tire", 0, "avarongt_tyre"),
    "glass":      ((.012, .016, .018), .0, .02, {"glass": .82}, "vehicle_vehglass", 0, "avarongt_glass"),
    "lens":       ((.90, .95, 1.0), .0, .02, {"glass": .06}, "vehicle_vehglass", 0, "avarongt_lens"),
    "lens_red":   ((.35, .004, .004), .0, .05, {"glass": .55}, "vehicle_vehglass", 0, "avarongt_lens_red"),
    "led":        ((.80, .92, 1.0), .0, .2, {"emit": 9.0}, "vehicle_lightsemissive", 0, "avarongt_led"),
    "beam":       ((.72, .88, 1.0), .0, .1, {"emit": 5.0}, "vehicle_lightsemissive", 0, "avarongt_led"),
    "led_red":    ((1.0, .012, .006), .0, .2, {"emit": 6.0}, "vehicle_lightsemissive", 0, "avarongt_led_red"),
    "led_amber":  ((1.0, .28, .01), .0, .3, {"emit": .15}, "vehicle_lightsemissive", 0, "avarongt_led_amber"),
    "leather":    ((.022, .021, .021), .0, .52, {}, "vehicle_interior2", 0, "avarongt_leather"),
    "leather_red": ((.20, .008, .010), .0, .48, {}, "vehicle_interior2", 0, "avarongt_leather_red"),
    "alcantara":  ((.016, .016, .017), .0, .95, {}, "vehicle_interior2", 0, "avarongt_leather"),
    "carpet":     ((.010, .010, .010), .0, 1.0, {}, "vehicle_interior2", 0, "avarongt_plastic"),
    "screen":     ((.10, .16, .22), .0, .1, {"emit": .7, "screen": True}, "vehicle_dash_emissive", 0, "avarongt_screen"),
    "media":      ((.10, .16, .22), .0, .1, {"emit": .7}, "vehicle_dash_emissive", 0, "avarongt_media"),
    "plate":      ((.02, .02, .022), .0, .3, {"plate": True}, "vehicle_licenseplate", 0, "avarongt_plate"),
}


def get(name):
    m = bpy.data.materials.get(name)
    if m:
        return m
    color, metal, rough, ex = SPEC[name][:4]
    m = bpy.data.materials.new(name)
    if not m.node_tree:
        m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    m.diffuse_color = (*color, 1)
    if "coat" in ex:
        b.inputs["Coat Weight"].default_value = ex["coat"]
        b.inputs["Coat Roughness"].default_value = 0.03
    if "emit" in ex:
        b.inputs["Emission Color"].default_value = (*color, 1)
        b.inputs["Emission Strength"].default_value = ex["emit"]
    if "glass" in ex:                       # getoentes Glas: Mischung aus Transparenz und Spiegelung
        out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
        tr, mix, fr = (nt.nodes.new(t) for t in ("ShaderNodeBsdfTransparent", "ShaderNodeMixShader", "ShaderNodeFresnel"))
        t = 1.0 - ex["glass"]
        tr.inputs[0].default_value = tuple(t * (.6 + .4 * c / max(color)) for c in color) + (1,)
        fr.inputs[0].default_value = 1.5
        gl = nt.nodes.new("ShaderNodeBsdfGlossy")
        gl.inputs["Roughness"].default_value = rough
        nt.links.new(fr.outputs[0], mix.inputs[0])
        nt.links.new(tr.outputs[0], mix.inputs[1])
        nt.links.new(gl.outputs[0], mix.inputs[2])
        nt.links.new(mix.outputs[0], out.inputs[0])
    if ex.get("flake"):
        lw, ramp = nt.nodes.new("ShaderNodeLayerWeight"), nt.nodes.new("ShaderNodeMix")
        ramp.data_type = "RGBA"
        lw.inputs[0].default_value = 0.35
        ramp.inputs[6].default_value = (color[0] * 1.35, color[1] * 1.6, color[2] * 1.5, 1)
        ramp.inputs[7].default_value = (color[0] * 0.42, 0, 0.001, 1)
        nt.links.new(lw.outputs["Facing"], ramp.inputs[0])
        nt.links.new(ramp.outputs[2], b.inputs["Base Color"])
    return m


def bind_textures(folder):
    """Texturen fuers Rendering. Im Spiel uebernimmt das der GTA-Shader."""
    for n in ("tyre", "leather", "leather_red", "plate", "plastic", "carpet"):
        image_into(n, f"{folder}/{SPEC[n][6]}.png")
    for n in ("screen", "media"):
        image_into(n, f"{folder}/{SPEC[n][6]}.png", emission=True)
    image_into("carbon", f"{folder}/avarongt_carbon_d.png")
    image_into("carbon", f"{folder}/avarongt_carbon_n.png", "Normal")
    image_into("tyre", f"{folder}/avarongt_tyre_n.png", "Normal")
    for n in ("leather", "leather_red"):
        image_into(n, f"{folder}/avarongt_leather_n.png", "Normal")


def image_into(name, path, socket="Base Color", uv="UVMap 0", emission=False):
    """Textur fuers Rendering einhaengen."""
    m = get(name)
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    img, uvn = nt.nodes.new("ShaderNodeTexImage"), nt.nodes.new("ShaderNodeUVMap")
    img.image, uvn.uv_map = bpy.data.images.load(path, check_existing=True), uv
    nt.links.new(uvn.outputs[0], img.inputs[0])
    if socket == "Normal":
        img.image.colorspace_settings.name = "Non-Color"
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.uv_map = uv
        nt.links.new(img.outputs[0], nm.inputs["Color"])
        nt.links.new(nm.outputs[0], b.inputs["Normal"])
    else:
        nt.links.new(img.outputs[0], b.inputs[socket])
    if emission:
        nt.links.new(img.outputs[0], b.inputs["Emission Color"])
    return m
