using GeometryBasics

# Coordinate system: x = East, y = North, z = Up
# House is centered at origin; south face at y = -house_depth/2

const ROOF_TILT_DEG = 30.0f0
const ROOF_TILT_RAD = deg2rad(ROOF_TILT_DEG)

# Panel axes (south-facing, tilted at ROOF_TILT from horizontal)
const PANEL_U = Vec3f(1, 0, 0)                                          # East (panel width)
const PANEL_V = Vec3f(0, cos(ROOF_TILT_RAD), sin(ROOF_TILT_RAD))       # up the slope
const PANEL_NORMAL = Vec3f(0, -sin(ROOF_TILT_RAD), cos(ROOF_TILT_RAD)) # outward normal

"""
    build_house(; width, depth, wall_height) -> Mesh

Simple gabled house. South face at y = -depth/2.
"""
function build_house(;
    width = 8.0f0,
    depth = 6.0f0,
    wall_height = 3.0f0,
)
    hw = width / 2
    hd = depth / 2
    ridge_z = wall_height + hd * tan(ROOF_TILT_RAD)

    verts = Point3f[
        (-hw, -hd,       0),      # 1  SW floor
        ( hw, -hd,       0),      # 2  SE floor
        ( hw,  hd,       0),      # 3  NE floor
        (-hw,  hd,       0),      # 4  NW floor
        (-hw, -hd, wall_height),  # 5  SW wall top
        ( hw, -hd, wall_height),  # 6  SE wall top
        ( hw,  hd, wall_height),  # 7  NE wall top
        (-hw,  hd, wall_height),  # 8  NW wall top
        (-hw,  0,  ridge_z),      # 9  W ridge
        ( hw,  0,  ridge_z),      # 10 E ridge
    ]

    faces = TriangleFace{Int}[
        # South wall
        (1, 2, 6), (1, 6, 5),
        # North wall
        (4, 3, 7), (4, 7, 8),
        # East wall
        (2, 3, 7), (2, 7, 6),
        # West wall
        (1, 4, 8), (1, 8, 5),
        # East gable
        (6, 7, 10),
        # West gable
        (5, 9, 8),
        # South roof slope (panels go here)
        (5, 6, 10), (5, 10, 9),
        # North roof slope
        (8, 9, 10), (8, 10, 7),
    ]

    return GeometryBasics.Mesh(verts, faces)
end

"""
    build_panels(; n_panels, panel_width, panel_height, ...) -> (meshes, centers)

Returns tessellated panel meshes and their centres, all south-facing at `ROOF_TILT_DEG`.
"""
function build_panels(;
    n_panels     = 3,
    panel_width  = 1.0f0,   # East-West (m)
    panel_height = 1.6f0,   # along slope (m)
    y_bottom     = -2.8f0,  # y-coord of panel bottom edge (on roof plane)
    z_bottom     = 3.1f0,   # z-coord of panel bottom edge (on roof plane)
    spacing      = 0.15f0,  # gap between panels
    standoff     = 0.08f0,  # distance above roof surface along panel normal
)
    total_span = n_panels * panel_width + (n_panels - 1) * spacing
    x_first    = -total_span / 2 + panel_width / 2

    meshes  = GeometryBasics.Mesh[]
    centers = Point3f[]

    for i in 1:n_panels
        cx = x_first + (i - 1) * (panel_width + spacing)

        # Bottom-edge midpoint on the roof plane, lifted by standoff along normal
        bottom_mid = Point3f(cx, y_bottom, z_bottom) + standoff * PANEL_NORMAL
        center     = bottom_mid + (panel_height / 2) * PANEL_V

        hw = (panel_width  / 2) * PANEL_U
        hh = (panel_height / 2) * PANEL_V
        bl = center - hw - hh
        br = center + hw - hh
        tr = center + hw + hh
        tl = center - hw + hh

        verts = Point3f[bl, br, tr, tl]
        faces = TriangleFace{Int}[(1, 2, 3), (1, 3, 4)]
        push!(meshes,  GeometryBasics.Mesh(verts, faces))
        push!(centers, center)
    end

    return meshes, centers
end

"""
    build_panel_grid(center, width, height; nu, nv) -> (mesh, vertices)

Build a subdivided `nu × nv` quad mesh for one panel and return both the
`GeometryBasics.Mesh` and the flat `Vector{Point3f}` of its `(nu+1)×(nv+1)`
vertices (row-major: u varies fastest).  The vertices are the sample points
used for shadow testing.
"""
function build_panel_grid(
    center::Point3f,
    width::Float32,
    height::Float32;
    nu = 20,
    nv = 32,
)
    nu1, nv1 = nu + 1, nv + 1
    vertices = Vector{Point3f}(undef, nu1 * nv1)
    for j in 0:nv
        v_coord = (j / nv - 0.5f0) * height
        for i in 0:nu
            u_coord = (i / nu - 0.5f0) * width
            vertices[j * nu1 + i + 1] = center + u_coord * PANEL_U + v_coord * PANEL_V
        end
    end

    faces = Vector{TriangleFace{Int}}(undef, 2 * nu * nv)
    k = 0
    for j in 0:nv-1
        for i in 0:nu-1
            bl = j * nu1 + i + 1
            br = bl + 1
            tl = (j + 1) * nu1 + i + 1
            tr = tl + 1
            k += 1; faces[k] = TriangleFace(bl, br, tr)
            k += 1; faces[k] = TriangleFace(bl, tr, tl)
        end
    end

    return GeometryBasics.Mesh(vertices, faces), vertices
end

"""
    build_tree(; position, ...) -> (trunk_mesh, canopy_mesh)

Cylinder trunk + sphere canopy, tessellated into triangles.
Default position is south-east of the house.
"""
function build_tree(;
    position        = Point3f(4.0f0, -6.0f0, 0.0f0),
    trunk_radius    = 0.2f0,
    trunk_height    = 2.5f0,
    canopy_radius   = 2.0f0,
    canopy_z        = 4.5f0,   # height of canopy sphere centre
    tessellation    = 24,
)
    trunk_top = position + Point3f(0, 0, trunk_height)
    trunk     = GeometryBasics.mesh(Tesselation(Cylinder(position, trunk_top, trunk_radius), tessellation))

    canopy_center = position + Point3f(0, 0, canopy_z)
    canopy        = GeometryBasics.mesh(Tesselation(Sphere(canopy_center, canopy_radius), tessellation))

    return trunk, canopy
end
