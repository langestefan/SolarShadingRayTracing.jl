using Raycore
using GeometryBasics

"""
    sample_panel(center, width, height; nu, nv) -> Vector{Point3f}

Generate a regular `nu × nv` grid of sample points on a panel surface.
Uses the module-level `PANEL_U` / `PANEL_V` axes from geometry.jl.
"""
function sample_panel(center::Point3f, width::Float32, height::Float32; nu = 10, nv = 16)
    points = Vector{Point3f}(undef, nu * nv)
    k = 0
    for i in 1:nu
        u = ((i - 0.5f0) / nu - 0.5f0) * width
        for j in 1:nv
            v = ((j - 0.5f0) / nv - 0.5f0) * height
            k += 1
            points[k] = center + u * PANEL_U + v * PANEL_V
        end
    end
    return points
end

"""
    build_obstacle_bvh(meshes) -> BVH

Combine any number of meshes into a single BVH used for shadow occlusion tests.
"""
build_obstacle_bvh(meshes) = Raycore.BVH(meshes)

"""
    compute_shading(sample_points, sun_dir, obstacle_bvh) -> BitVector

For each sample point, shoot a ray toward `sun_dir` and test occlusion.
Returns `true` for shaded points (ray hits an obstacle before reaching the sun).

`sun_dir` should be the zero vector when the sun is below the horizon; in that
case every point is marked as shaded.
"""
function compute_shading(
    sample_points::AbstractVector{Point3f},
    sun_dir::Vec3f,
    obstacle_bvh;
    offset::Float32 = 1f-3,
)
    n = length(sample_points)
    is_shaded = BitVector(undef, n)

    # Sun below horizon — all shaded
    if sun_dir == Vec3f(0, 0, 0) || sun_dir[3] <= 0
        fill!(is_shaded, true)
        return is_shaded
    end

    # Sun behind the panels — all shaded (self-shading by geometry)
    if sum(PANEL_NORMAL .* sun_dir) <= 0
        fill!(is_shaded, true)
        return is_shaded
    end

    ray_origin_offset = offset * PANEL_NORMAL  # nudge off surface

    for i in eachindex(sample_points)
        origin = sample_points[i] + ray_origin_offset
        ray    = Raycore.Ray(; o=origin, d=sun_dir, t_max=Inf32, time=0f0)
        hit, _, _, _ = Raycore.any_hit(obstacle_bvh, ray)
        is_shaded[i] = hit
    end

    return is_shaded
end

"""
    shading_loss(is_shaded) -> Float64

Fraction of the panel area that is shaded (0.0 = fully lit, 1.0 = fully shaded).
"""
shading_loss(is_shaded::BitVector) = count(is_shaded) / length(is_shaded)
