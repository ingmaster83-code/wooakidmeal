# frozen_string_literal: true
# 우아급식카드: 업종(상호 기준) × 지역 목록 페이지
require_relative 'cat_pages'

module WooaCatSite
  # 업종 => [slug, 상호 판별식]. 위에서부터 처음 맞는 하나로 분류한다.
  KINDS = {
    '편의점' => ['convenience', /GS25|지에스25|\ACU|씨유|세븐일레븐|이마트24|미니스톱|편의점/i],
    '치킨' => ['chicken', /치킨|통닭|BBQ|BHC|교촌|굽네|네네|페리카나|처갓집|멕시카나|호식이/i],
    '피자·버거' => ['pizza', /피자|버거|맘스터치|롯데리아|맥도날드|서브웨이/],
    '빵집' => ['bakery', /파리바게|뚜레쥬르|베이커리|제과|빵|도넛|던킨/],
    '분식·김밥' => ['snack', /분식|김밥|떡볶이|토스트|만두/],
    '중식' => ['chinese', /반점|중화|짬뽕|짜장|마라|양꼬치|훠궈/],
    '일식·돈가스' => ['japanese', /초밥|스시|돈까스|돈가스|우동|라멘|덮밥|규동/],
    '도시락·반찬' => ['lunchbox', /도시락|반찬|본죽|죽집|\A죽/],
    '국밥·한식' => ['korean', /국밥|해장국|설렁탕|곰탕|식당|한식|백반|찌개|갈비|삼겹|고기|국수|칼국수|냉면|밥상|보쌈|족발/]
  }.freeze

  def self.kind_of(name)
    KINDS.find { |_, (_, rx)| name =~ rx }&.first
  end

  class Generator < Jekyll::Generator
    safe true
    priority :low

    def generate(site)
      files = Dir.glob(File.join(site.source, '_rawdata/kidmeal_*.json')).reject { |f| File.basename(f) == 'kidmeal_raw.json' }
      items = files.flat_map do |f|
        JSON.parse(File.read(f, encoding: 'utf-8')).filter_map do |r|
          kind = WooaCatSite.kind_of(r['storeName'].to_s)
          next unless kind

          dong = r['dong'].to_s
          dong = WooaCat.recover_dong(r['addr']) || dong if dong.start_with?('기타') || dong.empty?
          hours = r['weekdayOpen'].to_s
          close = r['weekdayClose'].to_s
          extra = hours.empty? || (hours == '00:00' && close == '00:00') ? '' : "평일 #{hours}~#{close}"
          { name: r['storeName'], cats: [kind], sido: r['doShort'], city: r['sigungu'].to_s.strip, dong: dong,
            addr: r['addr'], phone: r['tel'].to_s, sub: kind, extra: extra,
            institution: r['institution'].to_s, itel: r['institutionTel'].to_s, ref: r['refDate'].to_s }
        end
      end

      builder = WooaCat::Builder.new(site, items, conf)
      n = builder.build
      site.pages.each do |page|
        sido = page.data['doShort']
        next unless sido && %w[do sigungu dong].include?(page.data['layout'])

        city = page.data['layout'] == 'do' ? nil : page.data['sigungu']
        dong = page.data['layout'] == 'dong' ? page.data['dong'] : nil
        page.data['catLinks'] = builder.links_for(sido, city, dong)
      end
      Jekyll.logger.info 'CatGenerator:', "업종×지역 페이지 #{n}개"
    end

    private

    def conf
      {
        slugs: KINDS.to_h { |c, v| [c, v[0]] },
        labels: KINDS.keys.to_h { |c| [c, "아동급식카드 #{c} 가맹점"] },
        title_tail: '결식아동 급식카드 사용처',
        index_title: '업종별 아동급식카드 가맹점 찾기',
        index_lead: '편의점, 치킨, 빵집처럼 업종을 고르면 아동급식카드를 쓸 수 있는 가게를 시도, 시군구, 동네별로 볼 수 있습니다.',
        source: '아동급식 가맹점 공공데이터 기준입니다. 업종은 상호의 단어로 나눈 것이라 실제와 다를 수 있고, 업종을 알 수 없는 가게는 빠져 있습니다. 가맹 여부와 구매 가능 품목은 결제 전에 확인하세요.',
        stats: method(:stats),
        faq: [
          ['급식카드로 무엇이든 살 수 있나요?', '지자체마다 1회 한도와 살 수 없는 품목이 정해져 있습니다. 담당 부서의 안내를 확인하세요.'],
          ['목록에 있는데 결제가 안 되면?', '가맹 해지나 단말기 문제일 수 있습니다. 가게와 시군구 담당 부서에 문의하세요.']
        ]
      }
    end

    def stats(list, _kind)
      lines = []
      inst = WooaHub.tally(list.map { |i| i[:itel].empty? ? '' : "#{i[:institution]} #{i[:itel]}" })
      lines << "담당 기관 문의: #{inst.first(3).map(&:first).join(', ')}" unless inst.empty?
      late = list.count { |i| i[:extra] =~ /~(2[1-3]|00|01|02):/ }
      lines << "평일 밤 9시 이후까지 여는 것으로 등록된 곳: #{WooaHub.comma(late)}곳" if late.positive?
      latest = list.map { |i| i[:ref] }.reject(&:empty?).max
      lines << "데이터 기준일(가장 최근): #{latest}" if latest
      return '' if lines.empty?

      %(<ul class="hub-facts">#{lines.map { |l| "<li>#{WooaHub.h(l)}</li>" }.join}</ul>)
    end
  end
end
