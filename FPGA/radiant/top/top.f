-L work
-reflib pmi_work
-reflib ovi_ice40up


"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/rtl/vga_timing.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/tb/tb_vga_timing.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/rtl/lab2_ta_counter.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/rtl/scene_renderer.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/tb/scene_renderer_tb.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/tb/tb_video_frame.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/rtl/demo_motion.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/rtl/track_renderer.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/tb/tb_track_frame.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/rtl/race_scene.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/rtl/car_sprite.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/tb/tb_sprite_frame.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/rtl/checkpoint_arches.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/rtl/reset_sync.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/rtl/fpga_top.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/tb/tb_physics_frames.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/radiant/pixel_pll/rtl/pixel_pll.v" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/rtl/tile_map_renderer.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/rtl/tile_palette.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/rtl/spi_byte_slave.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/rtl/spi_game_receiver.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/rtl/crc16_byte.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/tb/tb_spi_transport.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/rtl/map_tile_ram.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/rtl/map_upload_controller.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/rtl/map_palette_v1.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/rtl/map_overlay_renderer.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/rtl/race_time_hud.sv" 
"C:/Users/thanderson/Documents/GitHub/e155-final-project/FPGA/rtl/race_time_state.sv" 
-sv
-optionset VOPTDEBUG
+noacc+pmi_work.*
+noacc+ovi_ice40up.*

-vopt.options
  -suppress vopt-7033
-end

-gui
-top fpga_top
-vsim.options
  -suppress vsim-7033,vsim-8630,3009,3389
-end

-do "view wave"
-do "add wave /*"
-do "run -all"
