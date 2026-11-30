require "test_helper"
require "tmpdir"

class RecipeImageImporterTest < ActiveSupport::TestCase
  setup do
    @inbox = Pathname(Dir.mktmpdir)
    @dir = Pathname(Dir.mktmpdir)
  end

  teardown { [@inbox, @dir].each { FileUtils.remove_entry(_1) } }

  def png(name, width: 1024, height: 1536, color: "orange")
    MiniMagick.convert do |convert|
      convert.size("#{width}x#{height}")
      convert << "xc:#{color}"
      convert << @inbox.join(name).to_s
    end
  end

  def importer(known_ids = %w[cwm-001 cwm-002], inbox: @inbox)
    RecipeImageImporter.new(inbox: inbox, known_ids: known_ids, dir: @dir)
  end

  test "id_from reads ids from browser download names" do
    assert_equal "cwm-001", RecipeImageImporter.id_from("cwm-001 (1).png")
    assert_equal "cwm-014", RecipeImageImporter.id_from("CWM-014.PNG")
    assert_nil RecipeImageImporter.id_from("photo.png")
  end

  test "id_from rejects ids with extra digits instead of truncating them" do
    assert_nil RecipeImageImporter.id_from("cwm-2001.png")
    assert_nil RecipeImageImporter.id_from("cwm-0011.png")
  end

  test "a broken image is skipped and the rest still import" do
    File.write(@inbox.join("cwm-001.png"), "half a download")
    png("cwm-002.png")

    result = importer.call

    assert_equal ["cwm-002"], result[:imported]
    assert_includes result[:skipped].map(&:first), "cwm-001.png"
  end

  test "crops a portrait image to a 700x700 jpg" do
    png("cwm-001.png")

    result = importer.call

    assert_equal ["cwm-001"], result[:imported]
    image = MiniMagick::Image.open(@dir.join("cwm-001.jpg").to_s)
    assert_equal [700, 700], image.dimensions
    assert_equal "JPEG", image.type
  end

  test "skips unknown ids and non-images without writing anything" do
    png("cwm-999.png")
    File.write(@inbox.join("notes.txt"), "hi")

    result = importer(%w[cwm-001]).call

    assert_includes result[:skipped], ["cwm-999.png", "unknown recipe id"]
    assert_includes result[:skipped], ["notes.txt", "not an image"]
    assert_empty Dir.children(@dir)
  end

  test "re-importing overwrites the existing jpg" do
    png("cwm-001.png", color: "red")
    importer.call
    first = File.binread(@dir.join("cwm-001.jpg"))

    png("cwm-001.png", color: "blue")
    importer.call

    assert_not_equal first, File.binread(@dir.join("cwm-001.jpg"))
  end

  test "missing inbox imports nothing and reports every recipe as missing" do
    result = importer(inbox: @inbox.join("nope")).call

    assert_empty result[:imported]
    assert_equal %w[cwm-001 cwm-002], result[:missing]
  end

  test "missing lists known ids still without a photo" do
    png("cwm-001.png")

    assert_equal ["cwm-002"], importer.call[:missing]
  end
end
