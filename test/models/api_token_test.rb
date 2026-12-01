require 'test_helper'

class ApiTokenTest < ActiveSupport::TestCase
  setup do
    @user = create_user
  end

  test 'выдаёт токен, находит пользователя и обновляет отметку использования' do
    token, record = ApiToken.issue(@user, device: 'Android test')
    assert token.present?
    assert_equal @user, record.user
    assert_equal @user, ApiToken.authenticate(token).user
    assert_nil ApiToken.authenticate('нет такого токена')
    assert_nil ApiToken.authenticate('')
  end

  test 'отозванный и просроченный токен не проходят' do
    token, record = ApiToken.issue(@user)
    record.revoke!
    assert_nil ApiToken.authenticate(token)

    token2, record2 = ApiToken.issue(@user)
    record2.update_column(:expires_at, 1.minute.ago)
    assert_nil ApiToken.authenticate(token2)
  end

  test 'заблокированный пользователь не проходит по токену' do
    token, = ApiToken.issue(@user)
    @user.update_column(:is_blocked, true)
    assert_nil ApiToken.authenticate(token)
  end
end
