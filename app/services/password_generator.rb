# A random password for a staff member whose password a manager or admin
# resets (UsersController#reset_password). It is read aloud or copied by hand,
# so it leaves out characters that look alike (0/O, 1/l/I), and it always has
# a digit.
class PasswordGenerator
  LENGTH = 12
  CHARACTERS = (("a".."z").to_a + ("A".."Z").to_a + ("2".."9").to_a - %w[O l I]).freeze

  def self.call
    loop do
      password = Array.new(LENGTH) { CHARACTERS[SecureRandom.random_number(CHARACTERS.size)] }.join
      return password if password.match?(/\d/)
    end
  end
end
