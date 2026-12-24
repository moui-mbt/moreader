///|
fn main {
  let environment = @platform_host.app_environment()
  let runtime = @runtime.new_program_with_dimensions(
    program=@app.program_with_environment(environment),
    width=1080.0,
    height=720.0,
  )
  @apphost.run_app("MoReader", runtime)
  .render_all(
    @render_skia.from_env(platform=@render_skia.NativeGpuPlatform::Linux),
  )
  .backend(@platform_host.entry())
  .run()
}
