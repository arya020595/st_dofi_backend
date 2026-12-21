require "test_helper"

# Manifest.currently_out decides when crew and vessels are locked and released (Manifests::CheckAvailability).
class ManifestCurrentlyOutTest < ActiveSupport::TestCase
  {
    %w[draft draft] => false,
    %w[pending draft] => false,
    %w[amendment_required draft] => false,
    %w[approved draft] => true,
    %w[approved pending] => true,
    %w[approved amendment_required] => true,
    %w[approved approved] => false,
    %w[submitted draft] => true,
    %w[submitted submitted] => false
  }.each do |(port_out, port_in), out|
    test "port-out #{port_out} with port-in #{port_in} is #{'not ' unless out}currently out" do
      manifest = create(:manifest, port_out_status: port_out, port_in_status: port_in)

      assert_equal out, Manifest.currently_out.exists?(manifest.id)
    end
  end
end
