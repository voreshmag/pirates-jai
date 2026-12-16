#import "Basic";
#import "Window_Creation";
#import "Input";
#import "Simp";
#import "Math";
#import "Extensions/Linear";
#import "Extensions/Time";
#import "Extensions/Noise";
#import "Extensions/Image";

Player :: struct 
{
    pos: Vector2;
    size: Vector2;
    dir: Vector2 = .{ 0, 1 };
    velocity: float32;
    angular_velocity: float32;
}

Cannon_Ball :: struct
{
    pos: Vector2;
    dir: Vector2;
    duration: float32;
}

Splash_Circle :: struct
{
    pos: Vector2;
    duration: float32;
}

Settings :: struct
{
    // player
    acceleration: float32 = 25;
    deacceleration: float32 = 35;
    max_speed: float32 = 75; // TODO: rename to max_velocity
    max_angular_velocity: float32 = PI / 8.0;
    angular_acceleration: float32 = PI / 8.0;
    angular_deacceleration: float32 = PI / 6.0;

    // cannon balls
    cannon_ball_duration: float32 = 1;
    cannon_ball_velocity: float32 = 100;
    cannon_ball_size: float32 = 15;

    splash_circle_duration: float32 = 0.5;
    splash_circle_size: float32 = 20;
}

Resources :: struct
{
    ship_texture: Texture;
    sand_tileset: [16] Texture;
    sand_tileset_collisions: [16] Bitmap;
    sand_tileset_collisions_debug: [16] Texture;
    water_tile: Texture;
    cannon_ball: Texture;
    splash_circle: Texture;
    gradient_line: Texture;
}

get_rotated_vertices :: (origin: Vector2, size: Vector2, angle: float32) -> Vector2, Vector2, Vector2, Vector2 
{
    c := cos(angle);
    s := sin(angle);

    p0 := Vector2.{-size.x / 2.0,  size.y / 2.0 };
    p1 := Vector2.{ size.x / 2.0,  size.y / 2.0 };
    p2 := Vector2.{ size.x / 2.0, -size.y / 2.0 };
    p3 := Vector2.{-size.x / 2.0, -size.y / 2.0 };

    r0 := origin + Vector2.{ p0.x * c - p0.y * s, p0.x * s + p0.y * c };
    r1 := origin + Vector2.{ p1.x * c - p1.y * s, p1.x * s + p1.y * c };
    r2 := origin + Vector2.{ p2.x * c - p2.y * s, p2.x * s + p2.y * c };
    r3 := origin + Vector2.{ p3.x * c - p3.y * s, p3.x * s + p3.y * c };

    return r0, r1, r2, r3;
}

get_current_time_in_seconds :: () -> float64
{
    curr_timestamp, error := timestamp_now();
    return curr_timestamp.seconds + curr_timestamp.nanoseconds / 1000000000.0;
}

get_terrain_has_tile :: (terrain: []int, width: int, height: int, x: int, y: int) -> int
{
    if (x >= width || y >= height)
    {
        return 0;
    }

    return terrain[y * width + x];
}

get_collision_bitmap :: (collision_bitmap : *Bitmap, source_path : string)
{
    tile_bitmap: Bitmap;
    bitmap_loaded := bitmap_load(*tile_bitmap, source_path);
    defer deinit(*tile_bitmap);
    assert(bitmap_loaded);

    {
        height_bitmap_resolution : s32 = 8;
        bitmap_alloc(collision_bitmap, height_bitmap_resolution, height_bitmap_resolution, .R8);
        kernel_w := tile_bitmap.width / height_bitmap_resolution;
        kernel_h := tile_bitmap.height / height_bitmap_resolution;
        for y: 0..height_bitmap_resolution - 1
        {
            for x: 0..height_bitmap_resolution - 1
            { 
                i := y * height_bitmap_resolution + x;
                original_x := x * kernel_w;
                original_y := y * kernel_h;

                avg := 0;
                for k_y: 0..kernel_h - 1
                {
                    for k_x: 0..kernel_w - 1
                    {
                        color_components_count := cast(s32) tile_bitmap.format; // TODO: may not be correct
                        k_i := ((original_y + k_y) * tile_bitmap.width + (original_x + k_x)) * color_components_count;
                        if (color_components_count == 4)
                        {
                            alpha := tile_bitmap.data[k_i + 3];
                            avg += alpha;
                        }
                        else
                        {
                            avg += 255;
                        }
                    }
                }
                avg /= kernel_w * kernel_h;

                if avg > 255 / 2
                {
                    collision_bitmap.data[i] = 255;
                }
                else
                {
                    collision_bitmap.data[i] = 0;
                }
            }
        }
    }
}

load_resource :: (resources: *Resources)
{
    texture_loaded := texture_load_from_file(*resources.ship_texture, "kenney_piratepack/PNG/Retina/Ships/ship (1).png", srgb = false, build_mipmaps = false);
    assert(texture_loaded);

    texture_loaded = texture_load_from_file(*resources.water_tile, "kenney_piratepack/PNG/Retina/Tiles/tile_73.png", srgb = false, build_mipmaps = false);
    assert(texture_loaded);

    texture_loaded = texture_load_from_file(*resources.cannon_ball, "kenney_piratepack/PNG/Retina/Ship parts/cannonBall.png", srgb = false, build_mipmaps = false);
    assert(texture_loaded);

    texture_loaded = texture_load_from_file(*resources.splash_circle, "kenney_particle-pack/PNG (Transparent)/circle_03.png", srgb = false, build_mipmaps = false);
    assert(texture_loaded);
    
    texture_loaded = texture_load_from_file(*resources.gradient_line, "kenney_particle-pack/PNG (Transparent)/trace_07.png", srgb = false, build_mipmaps = false);
    assert(texture_loaded);

    // Tileset:
    //  0:00  1:00  2:00  3:00
    //    00    10    01    11
    //  4:01  5:01  6:01  7:01
    //    00    10    01    11
    //  8:10  9:10 10:10 11:10
    //    00    10    01    11
    // 12:11 13:11 14:11 15:11
    //    00    10    01    11
    
    paths := string.[
        "kenney_piratepack/PNG/Retina/Tiles/tile_73.png", // 0000 0  empty
        "kenney_piratepack/PNG/Retina/Tiles/tile_03.png", // 0001 1  bot left filled
        "kenney_piratepack/PNG/Retina/Tiles/tile_01.png", // 0010 2  bot right filled
        "kenney_piratepack/PNG/Retina/Tiles/tile_02.png", // 0011 3  bot filled
        "kenney_piratepack/PNG/Retina/Tiles/tile_33.png", // 0100 4  top right filled
        "kenney_piratepack/PNG/Retina/Tiles/tile_73.png", // 0101 5  (NOT USED) 
        "kenney_piratepack/PNG/Retina/Tiles/tile_17.png", // 0110 6  right filled
        "kenney_piratepack/PNG/Retina/Tiles/tile_21.png", // 0111 7  top left NOT filled
        "kenney_piratepack/PNG/Retina/Tiles/tile_35.png", // 1000 8  top left filled
        "kenney_piratepack/PNG/Retina/Tiles/tile_19.png", // 1001 9  left filled
        "kenney_piratepack/PNG/Retina/Tiles/tile_73.png", // 1010 10 (NOT USED)
        "kenney_piratepack/PNG/Retina/Tiles/tile_20.png", // 1011 11 top right NOT filled
        "kenney_piratepack/PNG/Retina/Tiles/tile_34.png", // 1100 12 top filled
        "kenney_piratepack/PNG/Retina/Tiles/tile_04.png", // 1101 13 bottom right NOT filled
        "kenney_piratepack/PNG/Retina/Tiles/tile_05.png", // 1110 14 bottom left NOT filled
        "kenney_piratepack/PNG/Retina/Tiles/tile_68.png"  // 1111 15 filled
    ];

    for path,i : paths
    {
        texture_loaded = texture_load_from_file(*resources.sand_tileset[i], path, srgb = false, build_mipmaps = false);
        assert(texture_loaded);
    
        // https://info.sonicretro.org/SPG:Solid_Tiles
        // build height arrays
        get_collision_bitmap(*resources.sand_tileset_collisions[i], path);
        texture_load_from_bitmap(*resources.sand_tileset_collisions_debug[i], *resources.sand_tileset_collisions[i]);
    }
}

main :: () 
{
    window := create_window(800, 600, "hello");
    assert(window != WT.INVALID_WINDOW);

    saved: Saved_Window_Info;
    toggle_fullscreen(window, true, *saved);

    set_render_target(window);

    font := load_font("", "Roboto-Regular.ttf", 28);

    settings: Settings;

    resources: Resources;
    load_resource(*resources);

    terrain_width :: 32;
    terrain_height :: 32;

    terrain_seed :: 1;
    terrain: [terrain_width * terrain_height]int;
    terrain_noise := make_noise(terrain_seed);
    terrain_noise_threshold := 0.2;
    terrain_noise_scale := 2.5;
    for y: 0..terrain_height - 1
    {
        for x: 0..terrain_width - 1
        {
            noise_val := gradient_noise(*terrain_noise, Vec2.{ cast(float32) x / terrain_width * terrain_noise_scale, cast(float32) y / terrain_height * terrain_noise_scale });
            if (noise_val > terrain_noise_threshold)
            {
                terrain[y * terrain_width + x] = 1;
            }
            else
            {
                terrain[y * terrain_width + x] = 0;
            }

        }
    }

    player: Player = .{ pos = .{100, 100}, size = .{-1, 100}, velocity = 0 };
    player.size.x = player.size.y * resources.ship_texture.width / resources.ship_texture.height; // size is driven by height

    cannon_balls_pool: [32]Cannon_Ball;
    for *cannon_ball : cannon_balls_pool
    {
        cannon_ball.duration = -1;
    }

    splash_circles_pool: [32]Splash_Circle;
    for *splash_circle : splash_circles_pool
    {
        splash_circle.duration = -1;
    }

    curr_time: float64 = get_current_time_in_seconds();
    last_time: float64 = 0;
    delta_time: float32 = 0;

    while true 
    {
        curr_time = get_current_time_in_seconds();
        delta_time = cast(float32) (curr_time - last_time);
        last_time = curr_time;

        update_window_events();
        
        for events_this_frame 
        {
            if it.type == .KEYBOARD && it.key_code == .ESCAPE
            {
                return;
            }
        }
                
        if input_button_states[Key_Code.SPACEBAR] & .START
        {
            for *cannon_ball : cannon_balls_pool
            {
                if (cannon_ball.duration == -1)
                {
                    cannon_ball.pos = player.pos;
                    cannon_ball.dir = .{ player.dir.y, -player.dir.x }; // or -y, x for another side
                    cannon_ball.duration = 0;
                    break;
                }
            }
        }

        if input_button_states[Key_Code.ARROW_UP] & .DOWN || input_button_states[#char "W"] & .DOWN
        {
            player.velocity += settings.acceleration * delta_time;
            if (player.velocity > settings.max_speed)
            {
                player.velocity = settings.max_speed;
            }
        }
        else if input_button_states[Key_Code.ARROW_DOWN] & .DOWN || input_button_states[#char "S"] & .DOWN
        {
            player.velocity -= settings.acceleration * delta_time;
            if (player.velocity < -settings.max_speed)
            {
                player.velocity = -settings.max_speed;
            }
        }
        else
        {
            if (player.velocity > 0)
            {
                player.velocity -= settings.deacceleration * delta_time;
            }
            else if (player.velocity < 0)
            {
                player.velocity += settings.deacceleration * delta_time;
            }

            if abs(player.velocity) < 0.1
            {
                player.velocity = 0.0;
            }
        }

        if input_button_states[Key_Code.ARROW_LEFT] & .DOWN || input_button_states[#char "A"] & .DOWN
        {
            player.angular_velocity += settings.angular_acceleration * delta_time;
            if (player.angular_velocity > settings.max_angular_velocity)
            {
                player.angular_velocity = settings.max_angular_velocity;
            }
        }
        else if input_button_states[Key_Code.ARROW_RIGHT] & .DOWN || input_button_states[#char "D"] & .DOWN
        {
            player.angular_velocity -= settings.angular_acceleration * delta_time;
            if (player.angular_velocity < -settings.max_angular_velocity)
            {
                player.angular_velocity = -settings.max_angular_velocity;
            }
        }
        else
        {
            if (player.angular_velocity > 0)
            {
                player.angular_velocity -= settings.angular_deacceleration * delta_time;
            }
            else if (player.angular_velocity < 0)
            {
                player.angular_velocity += settings.angular_deacceleration * delta_time;
            }

            if abs(player.angular_velocity) < 0.1
            {
                player.angular_velocity = 0.0;
            }
        }

        if (abs(player.angular_velocity) > 0)
        {
            player.dir = rotate(player.dir, player.angular_velocity * delta_time);
        }

        player.pos = player.pos + player.dir * player.velocity * delta_time;
        
        update_window(window);

        clear_render_target(0.1, 0.1, 0.15, 1);

        // DRAW_TILESET
        tile_size :: 50;

        // TODO: islands creation
        // TODO: islands colliders
                
        set_shader_for_images(*resources.water_tile);
        for y: 0..terrain_height - 1
        {
            for x: 0..terrain_width - 1
            {
                immediate_quad(
                    cast(float) x * tile_size, 
                    cast(float) y * tile_size, 
                    cast(float) x * tile_size + tile_size, 
                    cast(float) y * tile_size + tile_size, 
                    .{ 1, 1, 1, 1 });
            }
        }

        for y: 0..terrain_height - 1
        {
            for x: 0..terrain_width - 1
            {
                // lookup-table:
                // 1        | 1         | 1            | 1
                // top left | top right | bottom right | bottom left

                left_bot := get_terrain_has_tile(terrain, terrain_width, terrain_height, x, y);
                right_bot := get_terrain_has_tile(terrain, terrain_width, terrain_height, x + 1, y);
                right_top := get_terrain_has_tile(terrain, terrain_width, terrain_height, x + 1, y + 1);
                left_top := get_terrain_has_tile(terrain, terrain_width, terrain_height, x, y + 1);

                lookup_index: int = 
                      (left_top  << 3) 
                    | (right_top << 2) 
                    | (right_bot << 1) 
                    | (left_bot  << 0);

                set_shader_for_images(*resources.sand_tileset[lookup_index]);
                // set_shader_for_images(*resources.sand_tileset_collisions_debug[lookup_index]); // TODO: debug display of collisions

                alpha := 1.0;
                if lookup_index == 0 || lookup_index == 5 || lookup_index == 10
                {
                    alpha = 0.0;
                }

                immediate_quad(
                    cast(float) x * tile_size, 
                    cast(float) y * tile_size, 
                    cast(float) x * tile_size + tile_size, 
                    cast(float) y * tile_size + tile_size, 
                    .{ 1, 1, 1, alpha });
            }
        }
        // DRAW_TILESET
        
        // DRAW SPLASH CIRCLES
        {
            set_shader_for_images(*resources.splash_circle);

            for *splash_circle : splash_circles_pool
            {
                if (splash_circle.duration >= 0)
                {
                    splash_circle.duration += delta_time;
                    normalized_dur := splash_circle.duration / settings.splash_circle_duration;
                    if (normalized_dur < 1.0)
                    {
                        size := settings.splash_circle_size * sin(normalized_dur * PI / 2);
                        
                        immediate_quad(
                            splash_circle.pos.x - size / 2,
                            splash_circle.pos.y - size / 2,
                            splash_circle.pos.x + size / 2,
                            splash_circle.pos.y + size / 2,
                            .{ 1, 1, 1, 1 });
                    }
                    else
                    {
                        splash_circle.duration = -1;
                    }
                }
            }
        }
        // DRAW SPLASH CIRCLES

        // DRAW CANNON BALLS
        {
            set_shader_for_images(*resources.cannon_ball);
            for *cannon_ball : cannon_balls_pool
            {
                if (cannon_ball.duration != -1.0)
                {
                    cannon_ball.duration += delta_time;
                    normalized_dur := cannon_ball.duration / settings.cannon_ball_duration;
                    if (normalized_dur < 1.0)
                    {
                        size := settings.cannon_ball_size * cos(normalized_dur * PI / 4 /* don't want to scale to 0 */);
                        cannon_ball.pos += normalize(cannon_ball.dir) * delta_time * settings.cannon_ball_velocity;
                        
                        immediate_quad(
                            cannon_ball.pos.x - size / 2,
                            cannon_ball.pos.y - size / 2,
                            cannon_ball.pos.x + size / 2,
                            cannon_ball.pos.y + size / 2,
                            .{ 1, 1, 1, 1 });
                    }
                    else
                    {
                        cannon_ball.duration = -1;

                        for *splash_circle : splash_circles_pool
                        {
                            if (splash_circle.duration == -1)
                            {
                                splash_circle.duration = 0;
                                splash_circle.pos = cannon_ball.pos;
                            }
                        }
                    }
                }
            }
        }
        // DRAW CANNON BALLS

        // DRAW SHIP
        player_angle := to_angle(Vec2.{ player.dir.x, player.dir.y }) - PI / 2;
        
        {
            if abs(player.velocity) > 0
            {
                scale := abs(player.velocity) / settings.max_speed * 100 /* basic velocity */;

                set_shader_for_images(*resources.gradient_line);

                horizontal_offset := player.size.x * 0.5 - 20;
                vertical_offset := player.velocity / abs(player.velocity) * 30;
                left_pos := player.pos + Vector2.{ -player.dir.y, player.dir.x } * horizontal_offset - player.dir * vertical_offset;
                right_pos := player.pos + Vector2.{ player.dir.y, -player.dir.x } * horizontal_offset - player.dir * vertical_offset;

                p0, p1, p2, p3 := get_rotated_vertices(
                    left_pos,
                    Vector2.{ 100, scale },
                    player_angle
                );

                immediate_quad(p0, p1, p2, p3, .{ 0.7, 0.9, 1, 1 });
                
                p0, p1, p2, p3 = get_rotated_vertices(
                    right_pos,
                    Vector2.{ 100, scale },
                    player_angle
                );

                immediate_quad(p0, p1, p2, p3, .{ 0.7, 0.9, 1, 1 });
            }
        }

        set_shader_for_images(*resources.ship_texture);
        
        p0, p1, p2, p3 := get_rotated_vertices(
            player.pos,
            player.size,
            player_angle
        );

        immediate_quad(p0, p1, p2, p3, .{ 1, 1, 1, 1 });
        // DRAW SHIP

        // DRAW DEBUG TEXTS 
        win_x, win_y, win_width, win_height, ok := get_dimensions(window, false);

        builder: String_Builder;
        builder.allocator = temp;
        print_to_builder(*builder, "x% y% w% h%", win_x, win_y, win_width, win_height);
        text_str := builder_to_string(*builder);

        text_padding :: 32;
        text_width := prepare_text(font, text_str);
        text_height := get_baseline_height(font);
        draw_text(font, win_width - text_padding - text_width, win_height - text_padding - text_height, text_str);
        // DRAW DEBUG TEXTS 

        swap_buffers(window);
        
        reset_temporary_storage();
    }
}
