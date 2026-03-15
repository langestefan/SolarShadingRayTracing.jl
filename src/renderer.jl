using Raycore, GeometryBasics, GLMakie

# ------------------------------------------------------------------ #
# Types
# ------------------------------------------------------------------ #

struct RenderMaterial
    color     :: RGBf
    roughness :: Float32
end

struct RenderContext
    sun_dir   :: Vec3f      # unit vector toward sun (zero when below horizon)
    sun_color :: RGBf
    sun_intensity :: Float32
    materials :: Vector{RenderMaterial}
    ambient   :: Float32
end

struct Camera
    position :: Point3f
    forward  :: Vec3f
    right    :: Vec3f
    up       :: Vec3f
    fov_tan  :: Float32
end

# ------------------------------------------------------------------ #
# Camera helpers
# ------------------------------------------------------------------ #

function _cross3(a::Vec3f, b::Vec3f)
    Vec3f(
        a[2]*b[3] - a[3]*b[2],
        a[3]*b[1] - a[1]*b[3],
        a[1]*b[2] - a[2]*b[1],
    )
end

_norm3(v::Vec3f)      = sqrt(v[1]^2 + v[2]^2 + v[3]^2)
_normalize3(v::Vec3f) = v / _norm3(v)

"""
    make_camera(position, look_at; fov_deg) -> Camera

Build a right-handed look-at camera.  `up_hint` defaults to +Z.
"""
function make_camera(
    position :: Point3f,
    look_at  :: Point3f;
    up_hint  :: Vec3f  = Vec3f(0, 0, 1),
    fov_deg  :: Float32 = 40f0,
)
    fwd   = _normalize3(Vec3f(look_at) - Vec3f(position))
    right = _normalize3(_cross3(fwd, up_hint))
    up    = _normalize3(_cross3(right, fwd))
    return Camera(position, fwd, right, up, tan(deg2rad(fov_deg / 2)))
end

"""Default camera: south-west of the scene, angled toward the panels."""
default_camera() = make_camera(
    Point3f(-10f0, -16f0, 6f0),
    Point3f(0f0,    0f0,  2f0);
    fov_deg = 40f0,
)

function _camera_ray(cam::Camera, x, y, width, height)
    aspect = Float32(width) / Float32(height)
    ndcx   = (2f0 * (Float32(x) - 0.5f0) / Float32(width)  - 1f0) * aspect * cam.fov_tan
    ndcy   = (1f0 - 2f0 * (Float32(y) - 0.5f0) / Float32(height)) * cam.fov_tan
    dir    = _normalize3(cam.forward + ndcx * cam.right + ndcy * cam.up)
    return Raycore.Ray(; o = cam.position, d = dir, t_max = Inf32, time = 0f0)
end

# ------------------------------------------------------------------ #
# Shading
# ------------------------------------------------------------------ #

function _compute_normal(triangle, bary)
    v0, v1, v2 = Raycore.normals(triangle)
    u, v, w    = bary[1], bary[2], bary[3]
    n          = Vec3f(v0) * u + Vec3f(v1) * v + Vec3f(v2) * w
    len        = _norm3(n)
    return len > 0f0 ? n / len : Vec3f(0, 0, 1)
end

function _shade(bvh, ctx::RenderContext, triangle, dist, bary, ray)
    hit_point = ray.o + ray.d * dist
    normal    = _compute_normal(triangle, bary)
    mat       = ctx.materials[triangle.material_idx]

    base  = Vec3f(mat.color.r, mat.color.g, mat.color.b)
    color = base * ctx.ambient

    sun_dir = ctx.sun_dir
    if sun_dir != Vec3f(0, 0, 0)
        diffuse = max(0f0, sum(normal .* sun_dir))
        if diffuse > 0f0
            shadow_origin = hit_point + normal * 1f-3
            shadow_ray    = Raycore.Ray(; o = shadow_origin, d = sun_dir, t_max = Inf32, time = 0f0)
            shadow_hit, _, _, _ = Raycore.any_hit(bvh, shadow_ray)
            if !shadow_hit
                sun_col = Vec3f(ctx.sun_color.r, ctx.sun_color.g, ctx.sun_color.b)
                color  += base .* (sun_col * (diffuse * ctx.sun_intensity))
            end
        end
    end

    r, g, b = clamp(color[1], 0f0, 1f0), clamp(color[2], 0f0, 1f0), clamp(color[3], 0f0, 1f0)
    return RGBf(r, g, b)
end

# ------------------------------------------------------------------ #
# Main render function
# ------------------------------------------------------------------ #

"""
    render_scene(bvh, ctx, cam; width, height, sky_color) -> Matrix{RGBf}

CPU multithreaded ray tracer.  Returns a `height × width` image matrix.
"""
function render_scene(
    bvh, ctx::RenderContext, cam::Camera;
    width     :: Int  = 800,
    height    :: Int  = 500,
    sky_color :: RGBf = RGBf(0.53f0, 0.73f0, 0.94f0),
)
    # img[x, y] layout — first index = column (x), second = row (y, bottom-to-top)
    # compatible with GLMakie's image!() convention
    img = Matrix{RGBf}(undef, width, height)
    Threads.@threads for y in 1:height
        for x in 1:width
            ray                  = _camera_ray(cam, x, y, width, height)
            hit, tri, dist, bary = Raycore.closest_hit(bvh, ray)
            img[x, height + 1 - y] = hit ? _shade(bvh, ctx, tri, dist, bary, ray) : sky_color
        end
    end
    return img
end

# ------------------------------------------------------------------ #
# Scene assembly (needs geometry.jl already included)
# ------------------------------------------------------------------ #

"""
    build_render_scene() -> (bvh, materials)

Assemble the full scene BVH with per-triangle material metadata (mesh index).

Geometry order (= material index):
  1 house | 2 ground | 3 trunk | 4 canopy | 5-7 panels
"""
function build_render_scene()
    house_mesh              = build_house()
    ground_mesh             = build_ground()
    trunk_mesh, canopy_mesh = build_tree()
    panel_meshes, _         = build_panels()

    geometries = [house_mesh, ground_mesh, trunk_mesh, canopy_mesh, panel_meshes...]
    bvh = Raycore.BVH(geometries)

    materials = [
        RenderMaterial(RGBf(0.80, 0.78, 0.72), 0.30f0),  # 1 house  — warm concrete
        RenderMaterial(RGBf(0.28, 0.50, 0.18), 0.25f0),  # 2 ground — grass
        RenderMaterial(RGBf(0.45, 0.28, 0.10), 0.15f0),  # 3 trunk  — brown bark
        RenderMaterial(RGBf(0.14, 0.40, 0.10), 0.20f0),  # 4 canopy — dark green
        RenderMaterial(RGBf(0.08, 0.12, 0.32), 0.04f0),  # 5 panel
        RenderMaterial(RGBf(0.08, 0.12, 0.32), 0.04f0),  # 6 panel
        RenderMaterial(RGBf(0.08, 0.12, 0.32), 0.04f0),  # 7 panel
    ]

    return bvh, materials
end
