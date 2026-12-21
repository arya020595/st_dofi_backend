# Synthesized image payloads for upload tests (no binary fixtures checked in).
module ImageFixtures
  # Minimal valid 1x1 transparent PNG.
  def png_bytes
    Base64.decode64("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")
  end

  def png_upload(name = "catch.png", bytes: png_bytes)
    Rack::Test::UploadedFile.new(StringIO.new(bytes), "image/png", original_filename: name)
  end
end
