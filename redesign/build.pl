use strict; use warnings;
use Digest::SHA qw(sha1_hex);
use JSON::PP;
# Static-site generator for the redesign. Run from repo root:  perl redesign/build.pl
# Assembles pages from shared partials (head/header/footer) + page bodies + content.json data.
# No per-page duplication: the design system lives in assets/redesign.css and these partials.

sub slurp { my ($f)=@_; open(my $fh,'<:raw',$f) or die "read $f: $!"; local $/; my $c=<$fh>; close $fh; return $c; }
sub spit  { my ($f,$c)=@_; open(my $fh,'>:raw',$f) or die "write $f: $!"; print $fh $c; close $fh; }
# Content-hash cache-bust: the ?v changes only when a file's CONTENTS change — never on a
# rebuild or branch checkout. Deterministic across machines/branches, so generated HTML no
# longer churns (and merges stop conflicting on every page). mtime-based busting did the opposite.
sub fver { my ($f)=@_; return (-e $f) ? substr(sha1_hex(slurp($f)),0,10) : '1'; }

my $head   = slurp("redesign/partials/head.html");
my $header = slurp("redesign/partials/header.html");
my $footer = slurp("redesign/partials/footer.html");
# Cache-bust the stylesheet by its content hash so CSS edits reach browsers (and only then).
my $CSSVER = fver("assets/redesign.css");
# The Exchange assets (content-hash cache-bust, same scheme as the stylesheet).
my $EXVER   = fver("assets/exchange.css");
my $EXJSVER = fver("assets/exchange-ticker.js");
my $EXIXVER = fver("assets/exchange.js");

sub render_page {
  my (%o) = @_;   # out,title,desc,canonical,active,body
  my $h = $head;
  $h =~ s/\{\{TITLE\}\}/$o{title}/g;
  $h =~ s/\{\{DESC\}\}/$o{desc}/g;
  $h =~ s/\{\{CANONICAL\}\}/$o{canonical}/g;
  $h =~ s/\{\{CSSV\}\}/$CSSVER/g;
  $h =~ s/\{\{EXV\}\}/$EXVER/g;
  $h =~ s/\{\{EXJS\}\}/$EXJSVER/g;
  my $hdr = $header;
  for my $k (qw(OVERVIEW ECOSYSTEM LEDGER ENTITIES EXCHANGE BRIEFING ABOUT JOIN)) {
    my $val = (lc($k) eq ($o{active}//'')) ? 'class="active"' : '';
    $hdr =~ s/\{\{ACTIVE_$k\}\}/$val/g;
  }
  spit($o{out}, $h . $hdr . $o{body} . $footer);
  print "built  $o{out}\n";
}

# ---------- parse content.json articles ----------
my $cj = slurp("content.json");
my @arts;
if ($cj =~ /"articles":\s*\[(.*?)\],\s*"entities"/s) {
  my $block = $1;
  while ($block =~ /\{([^{}]*)\}/g) {
    my $o = $1; my %a;
    $a{slug}  = $1 if $o =~ /"slug":"([^"]*)"/;
    $a{title} = $1 if $o =~ /"title":"([^"]*)"/;
    $a{type}  = $1 if $o =~ /"type":"([^"]*)"/;
    $a{theme} = ($o =~ /"theme":"([^"]*)"/) ? $1 : '';
    $a{layer} = ($o =~ /"layer":(\d+)/) ? $1 : '';
    $a{date}  = ($o =~ /"date":"([^"]*)"/) ? $1 : '';
    $a{status}= ($o =~ /"status":"([^"]*)"/) ? $1 : '';
    $a{url}   = $1 if $o =~ /"url":"([^"]*)"/;
    $a{read}  = ($o =~ /"readMinutes":(\d+)/) ? $1 : '';
    $a{dek}   = ($o =~ /"dek":"((?:\\.|[^"\\])*)"/) ? $1 : '';
    push @arts, \%a;
  }
}
# Link Macro theses into the nine layers so they show in the layer explorer (and
# under the matching layer filter) rather than leaving those layers thin on live work.
my %MACRO_LAYER = (
  'macro-01-trophy-to-operating'        => 4,   # Capital
  'macro-02-mco-consolidation'          => 3,   # Clubs / MCO
  'macro-03-usa-mega-cycle'             => 1,   # Governance
  'macro-05b-sportainment-survive-2028' => 2,   # Leagues
  'macro-08-streaming-native-limits'    => 6,   # Media
);
$_->{layer} = $MACRO_LAYER{$_->{slug}} for grep { exists $MACRO_LAYER{$_->{slug}} } @arts;
# The athlete economy — filed under People (the player as owner), a full live article.
# Not a single-person portrait, so it stays out of the "People Shaping the Game" row,
# but is_person files it under the People category in the feed/record and This Week.
push @arts, {slug=>'l4-athletes-cap-table', title=>"The player is no longer the face. He's on the cap table.", type=>'Profile', theme=>'', layer=>'', date=>'2026-08-17', read=>9, status=>'live', featured=>0, is_person=>1, url=>'/posts/l4-athletes-cap-table.html', dek=>"Footballers used to retire into coaching or punditry. Now they found chemicals firms, cognac houses and wearables, and take equity in AI \xE2\x80\x94 a structured map of how players became businesspeople, and why ownership is not the same as operating."};
# Como 1907 — Layer 3 club case study (tourism-funded model). Full live article.
push @arts, {slug=>'l3-como-1907', title=>"The club that sells a lake.", type=>'Case study', theme=>'', layer=>3, date=>'2026-08-20', read=>7, status=>'live', featured=>0, is_person=>0, url=>'/posts/l3-como-1907.html', dek=>"Como 1907 rose from bankruptcy to the Champions League in six years, and it is the smartest brand-building operation in football \xE2\x80\x94 but does the business actually pay for itself?"};
# FSG / Liverpool staged-control sale — Layer 4 (Capital). Full live article.
push @arts, {slug=>'l4-fsg-liverpool', title=>"Football stopped selling clubs. It started selling claims on them.", type=>'Case study', theme=>'', layer=>4, date=>'2026-08-29', read=>7, status=>'live', featured=>0, is_person=>0, url=>'/posts/l4-fsg-liverpool.html', dek=>"FSG's sale of a Liverpool stake was reported everywhere as a minority investment. Read the terms and it is a two-stage sale, with the second stage already priced."};
# Football inflation — Macro thesis on whether spending controls actually work. This Week lead.
push @arts, {slug=>'macro-football-inflation', title=>"Can football inflation be controlled?", type=>'Macro', theme=>'', layer=>'', date=>'2026-09-18', read=>9, status=>'live', featured=>0, is_person=>0, url=>'/posts/macro-football-inflation.html', dek=>"Twenty years of financial rules have made football's spending safer \xE2\x80\x94 not smaller. The regimes that measure after the fact keep hosting record windows; the ones that gate a transfer before it happens are the only controls that have ever stopped one."};
# On / Mbappé — Layer 7 commercial case study on the challenger-brand athlete bet. This Week card.
push @arts, {slug=>'l7-on-mbappe', title=>"On is running the Jordan play. At full price.", type=>'Case study', theme=>'', layer=>7, date=>'2026-09-18', read=>6, status=>'live', featured=>0, is_person=>0, url=>'/posts/l7-on-mbappe.html', dek=>"A challenger running brand has bet on one athlete to open football the way Nike once bet on Michael Jordan to open basketball. On has run a version of this play before, with Roger Federer. The two deals share a structure. They do not share a risk."};
# Manchester City recount — Layer 1 (Governance). Financial impact of the charges; This Week lead.
push @arts, {slug=>'l1-city-recount', title=>"City\xE2\x80\x99s title premium was \xC2\xA33.9m. The larger sums lie elsewhere.", type=>'Case study', theme=>'', layer=>1, date=>'2026-09-27', read=>7, status=>'live', featured=>0, is_person=>0, url=>'/posts/l1-city-recount.html', author=>'Ali Ahmed', author_url=>'https://www.linkedin.com/in/ali-ahmed-423892196/', author_img=>'assets/img/authors/ali-ahmed.jpg', dek=>"An independent commission has reportedly found Manchester City guilty on 114 of 115 Premier League charges. The debate is about titles; the money is in Champions League places \xE2\x80\x94 and the largest claim is not the one most often named."};
# City beneficiaries — filed under Leagues (Layer 2): who else gained from the ADUG money. This Week lead.
push @arts, {slug=>'l1-city-beneficiaries', title=>"Only City is in the dock. The whole game shared the growth.", type=>'Case study', theme=>'', layer=>2, date=>'2026-10-11', read=>9, status=>'live', featured=>0, is_person=>0, url=>'/posts/l1-city-beneficiaries.html', author=>'Marcus Puhalj', author_url=>'https://www.linkedin.com/in/marcus-puhalj-47706a385/', author_img=>'assets/img/authors/marcus-puhalj.jpg', dek=>"Manchester City were found guilty on 114 charges of inflating revenue by more than \xC2\xA3900m over nine seasons. But the club was not the only beneficiary of the Abu Dhabi money \xE2\x80\x94 the whole English game shared the growth."};
# Chelsea transfer strategy — Layer 3 (Clubs): amortisation, player trading, academy-sale profit. This Week lead.
push @arts, {slug=>'l1-chelsea-transfer-strategy', title=>"A look into Chelsea's 'unique' transfer strategy.", type=>'Case study', theme=>'', layer=>3, date=>'2026-10-19', read=>7, status=>'live', featured=>0, is_person=>0, url=>'/posts/l1-chelsea-transfer-strategy.html', author=>'Marcus Puhalj', author_url=>'https://www.linkedin.com/in/marcus-puhalj-47706a385/', author_img=>'assets/img/authors/marcus-puhalj.jpg', dek=>"Chelsea's transfer business has raised eyebrows since the 2022 takeover \xE2\x80\x94 long contracts that spread fees thin, heavy player trading, and academy sales booked as near-pure profit. After another change at the top, what comes next?"};
# Football education gap — Layer 1 analysis: 253 programmes mapped across football's business education. This Week lead (Editor's Selection).
push @arts, {slug=>'l1-football-education-gap', title=>"What do the football universities teach?", type=>'Case study', theme=>'', layer=>1, date=>'2026-10-24', read=>7, status=>'live', featured=>0, is_person=>0, url=>'/posts/l1-football-education-gap.html', author=>'Ali Ahmed', author_url=>'https://www.linkedin.com/in/ali-ahmed-423892196/', author_img=>'assets/img/authors/ali-ahmed.jpg', dek=>"We mapped 253 programmes from 149 providers that train people for football's business side. Data is now one of the best-taught subjects, but mostly to analysts \xE2\x80\x94 of the 91 degrees built to train the people who will run clubs, only six make it a core subject."};
# McDonald's World Cup exit — Layer 7 (Commercial): why a four-yearly sponsorship no longer fits, and what it means for FIFA's sponsor list. This Week card.
push @arts, {slug=>'l7-mcdonalds-world-cup-exit', title=>"McDonald's didn't leave football. It left the four-week rental.", type=>'Case study', theme=>'', layer=>7, date=>'2026-11-05', read=>6, status=>'live', featured=>0, is_person=>0, url=>'/posts/l7-mcdonalds-world-cup-exit.html', author=>'Anthony Raad', author_url=>'https://www.linkedin.com/in/anthony-raad/', author_img=>'assets/img/authors/anthony-raad.jpg', dek=>"McDonald's is leaving the World Cup after 32 years, but not football. Why a four-yearly tournament no longer fits its marketing, and what that means for FIFA's sponsor list."};
# Women's football ecosystem — Layer 1 analysis: audiences/capital rising fast, but revenue concentrated in three clubs and broadcast money thin. This Week lead (Editor's Selection).
push @arts, {slug=>'l1-womens-football-ecosystem', title=>"An Emerging Ecosystem: The Business Behind the Evolution of Women's Football", type=>'Case study', theme=>'', layer=>1, date=>'2026-11-08', read=>9, status=>'live', featured=>0, is_person=>0, url=>'/posts/l1-womens-football-ecosystem.html', author=>'Marcus Puhalj', author_url=>'https://www.linkedin.com/in/marcus-puhalj-47706a385/', author_img=>'assets/img/authors/marcus-puhalj.jpg', dek=>"Crowds and revenues in women's football are growing fast, but three clubs earn almost half the money and broadcasting brings in little. What it takes to turn momentum into a sustainable industry."};
# Players are the distribution — Layer 4 (Capital): players as investors, and what the funds really buy. This Week card.
push @arts, {slug=>'l4-players-are-the-distribution', title=>"Footballers became investors. The funds are selling their names.", type=>'Case study', theme=>'', layer=>4, date=>'2026-10-11', read=>8, status=>'live', featured=>0, is_person=>0, url=>'/posts/l4-players-are-the-distribution.html', author=>'Anthony Raad', author_url=>'https://www.linkedin.com/in/anthony-raad/', author_img=>'assets/img/authors/anthony-raad.jpg', dek=>"A generation ago the story about footballers and money was bankruptcy. Now players invest in clubs, leagues and funds \xE2\x80\x94 but in almost every deal an institution leads, and what it wants is not the player's cheque but his credibility and audience."};
# Streamers renting football's podcasts — Layer 6 (Media). Full live article.
push @arts, {slug=>'l6-streamers-rent-podcasts', title=>"Streamers are renting football's podcasts. Audience included.", type=>'Trend', theme=>'', layer=>6, date=>'2026-08-28', read=>8, status=>'live', featured=>0, is_person=>0, url=>'/posts/l6-streamers-rent-podcasts.html', dek=>"Disney+ and Netflix have attached themselves to football's two biggest talk shows. Neither discovered an audience \xE2\x80\x94 both are paying for access to audiences outside media capital had already consolidated."};
# AI value chain (Part 1) — Layer 8 case study: where AI is actually bought across a club's value chain, who supplies it, and the gap between the steps. This Week lead (Editor's Selection).
push @arts, {slug=>'l8-ai-value-chain', title=>"Football can buy AI for every step. It cannot buy the link. (Part 1)", type=>'Case study', theme=>'', layer=>8, date=>'2026-11-17', read=>9, status=>'live', featured=>0, is_person=>0, url=>'/posts/l8-ai-value-chain.html', author=>'Marcus Puhalj', author_url=>'https://www.linkedin.com/in/marcus-puhalj-47706a385/', author_img=>'assets/img/authors/marcus-puhalj.jpg', dek=>"Clubs can buy AI for almost every step of the value chain, from scouting to ticketing, and the suppliers are multiplying. The first part of a four-part study maps where demand is real, who supplies it, and the one thing no vendor sells \xE2\x80\x94 the link between the steps."};
# AI by club size (Part 2) — Layer 8 case study: splits the AI picture by the size of the club. This Week card (Editor's Selection), in place of Michele Kang.
push @arts, {slug=>'l8-ai-club-size', title=>"Football's need for AI holds below the top. The money does not. (Part 2)", type=>'Case study', theme=>'', layer=>8, date=>'2026-11-19', read=>8, status=>'live', featured=>0, is_person=>0, url=>'/posts/l8-ai-club-size.html', author=>'Ali Ahmed', author_url=>'https://www.linkedin.com/in/ali-ahmed-423892196/', author_img=>'assets/img/authors/ali-ahmed.jpg', dek=>"The second part of a four-part study of AI in football splits the market by the size of the club: who needs AI, who can pay for it, and who buys for the clubs that cannot \xE2\x80\x94 because below the top, need and money part ways."};
# Agent fees — Layer 5 (Agencies): FA vs FIFA data on whether agents take a bigger cut or the market just grew. Full live article (not featured in This Week, per request).
push @arts, {slug=>'l5-agent-fees', title=>"Agent fees doubled. The agents' cut barely moved.", type=>'Case study', theme=>'', layer=>5, date=>'2026-11-27', read=>6, status=>'live', featured=>0, is_person=>0, url=>'/posts/l5-agent-fees.html', author=>'Loan-Henri Michea', author_url=>'https://www.linkedin.com/in/loan-henri-michea-098031252/', author_img=>'assets/img/authors/loan-henri-michea.jpg', dek=>"Agent fees have doubled since 2019, but agents' share of transfer spending has stayed near a tenth. A fee cap on the rate may miss what is really driving the bill."};
# AI geography (Part 3) — Layer 8 case study: the tools are the same everywhere; who buys (club, league or state) changes by region. This Week lead (Editor's Selection).
push @arts, {slug=>'l8-ai-geography', title=>"AI in football is sold everywhere. Geography decides who signs. (Part 3)", type=>'Case study', theme=>'', layer=>8, date=>'2026-12-06', read=>8, status=>'live', featured=>0, is_person=>0, url=>'/posts/l8-ai-geography.html', author=>'Anthony Raad', author_url=>'https://www.linkedin.com/in/anthony-raad/', author_img=>'assets/img/authors/anthony-raad.jpg', dek=>"The tools and prices are the same in every region. What changes across Europe, North America and the Gulf is who buys \xE2\x80\x94 the club, the league, or the state \xE2\x80\x94 and so who is placed to close the gap between them. The third part of a four-part study of AI in football."};
# Canadian football (Layer 2, Leagues) — case study on Canada's professional ecosystem after the home World Cup: MLS franchises vs the Canadian Premier League. This Week card (Editor's Selection), in place of Khaldoon.
push @arts, {slug=>'l1-canadian-football-crossroads', title=>"Canadian football: a market at a crossroads", type=>'Case study', theme=>'', layer=>2, date=>'2026-12-07', read=>9, status=>'live', featured=>0, is_person=>0, url=>'/posts/l1-canadian-football-crossroads.html', author=>'Marcus Puhalj', author_url=>'https://www.linkedin.com/in/marcus-puhalj-47706a385/', author_img=>'assets/img/authors/marcus-puhalj.jpg', dek=>"In the aftermath of a home World Cup, Canadian football finds itself confronting a fundamental contradiction. While the country's demand for the game continues to develop, the commercial foundations of its professional ecosystem remain fragile. Between the uncertainty surrounding its MLS franchises and the gradual emergence of the Canadian Premier League, what might the next generation of Canadian football look like on and off the pitch?"};
# AI archetypes (Part 4, final) — Layer 8 case study: the gap map and the four archetypes of AI opportunity in football. Standalone premium page (self-contained HTML in /posts, NOT built from a src-post), so it is excluded from the build_article loop. This Week lead (Editor's Selection).
push @arts, {slug=>'l8-ai-archetypes', title=>"Football and AI: what are the opportunities? (Part 4)", type=>'Case study', theme=>'', layer=>8, date=>'2026-12-24', read=>12, status=>'live', featured=>0, is_person=>0, standalone=>1, url=>'/posts/l8-ai-archetypes.html', dek=>"The final part of a four-part study of AI in football: a map of where value actually gets unlocked across the game, and the four archetypes of AI opportunity that follow from it."};
# Wrexham — Layer 3 (Clubs) case study: the fan-owned, actor-bought club as a business, and what its valuation rests on. Standalone premium page (self-contained HTML in /posts, excluded from the build_article loop). This Week card (Editor's Selection), in place of Agent fees.
push @arts, {slug=>'l1-wrexham-story', title=>"Wrexham: a Hollywood story still waiting for its ending", type=>'Case study', theme=>'', layer=>3, date=>'2026-12-24', read=>13, status=>'live', featured=>0, is_person=>0, standalone=>1, url=>'/posts/l1-wrexham-story.html', author=>'Anthony Raad', author_url=>'https://www.linkedin.com/in/anthony-raad/', author_img=>'assets/img/authors/anthony-raad.jpg', dek=>"How two actors turned a fan-owned, fifth-tier Welsh club into one of football\xE2\x80\x99s most talked-about businesses, and the Premier League bet its price still depends on."};
# WSL and betting — Macro / Women's football: why the WSL's betting ban costs the league almost nothing, where the betting money sits, and the choice it leaves to the clubs. Standalone premium page (self-contained HTML in /posts, excluded from the build_article loop). This Week card (Editor's Selection), in place of Joan Laporta.
push @arts, {slug=>'wsl-said-no-to-betting', title=>"The WSL and betting: should it say yes to the money?", type=>'Macro', theme=>'', layer=>'', date=>'2026-12-31', read=>6, status=>'live', featured=>0, is_person=>0, standalone=>1, url=>'/posts/wsl-said-no-to-betting.html', author=>'Anthony Raad', author_url=>'https://www.linkedin.com/in/anthony-raad/', author_img=>'assets/img/authors/anthony-raad.jpg', dek=>"Why the WSL\xE2\x80\x99s betting ban costs the league almost nothing, where the betting money in women\xE2\x80\x99s football really sits, and the harder choice it leaves to the clubs."};
my @live = sort { $b->{date} cmp $a->{date} } grep { $_->{status} eq 'live' } @arts;

my @mon = qw(Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec);
sub fmtdate { my ($d)=@_; return '' unless $d =~ /^(\d{4})-(\d{2})-(\d{2})/; return "$3 $mon[$2-1] $1"; }
sub esc { my ($s)=@_; $s//=''; $s =~ s/&/&amp;/g; $s =~ s/</&lt;/g; $s =~ s/>/&gt;/g; return $s; }

# Curiosity-driven one-line hooks for cards + feed summaries (fall back to the dek).
# macro-01 deliberately keeps its full dek (used as the Editor's Selection lead).
my %HOOK = (
  # live
  'l3-como-1907'                     => 'Como rose to the Champions League in six years. But does it pay for itself?',
  'l4-fsg-liverpool'                 => 'FSG’s Liverpool deal reads as a minority stake. It prices a takeover.',
  'l6-streamers-rent-podcasts'       => 'Disney+ and Netflix rent the shows. The builders own them.',
  'profile-gary-neville'             => 'His club and hotels lose money. The one asset the market keeps buying is his voice.',
  'profile-nasser-al-khelaifi'       => 'He owns none of it — yet he chairs PSG, beIN and Europe’s clubs, and sits on the FIFA Council.',
  'l7-on-mbappe'                     => 'On bet on Mbappé to open football — the way Nike once bet on Jordan.',
  'macro-08-streaming-native-limits' => 'Everyone expected one streamer to own football. None did — so who\'s next?',
  'l8-data-led-underdogs'            => 'Mid-budget clubs keep overperforming. Is the edge just a data stack?',
  'macro-05b-sportainment-survive-2028' => 'The money has arrived. Which small-sided format survives to 2028?',
  'macro-01-trophy-to-operating'     => 'Owners once bought clubs for prestige. Now for returns — what changes?',
  'l3-barcelona-crisis-recovery'     => 'Barcelona sold its future to survive. Real recovery — or borrowed time?',
  'l4-pif-phase-2'                    => 'PIF dropped sport from its priorities. A retreat — or a longer game?',
  'macro-02-mco-consolidation'        => 'Half of Europe\'s top clubs now sit inside groups. But can any actually run one?',
  'macro-03-usa-mega-cycle'           => 'US soccer built its audience over 20 years. Why is capital only arriving now?',
  'l6-apple-mls-case-study'           => 'Apple\'s $2.5bn all-in MLS paywall lasted three years. What broke it?',
  'l6-bein-mena-fragmentation'        => 'Everyone wrote beIN off as declining. The renewals say otherwise. Why?',
  # in-production
  'l1-afc-saff-professionalising'     => 'Asia\'s federations have 24 months to build what took others decades. Can they?',
  'l1-fifa-mega-events'               => 'FIFA now runs a mega-event nearly every year. Sanctioning body — or rights machine?',
  'l1-fifa-ffe-world-cup-sale'        => 'FIFA just had its richest year ever. So why is it selling a slice of the World Cup?',
  'l1-national-regulators'            => 'The UK just put football under a state regulator. Who\'s next — and why now?',
  'l1-uefa-legal-pressure'            => 'Three legal fronts are closing in on UEFA at once. How much control is left?',
  'l2-dtc-or-die'                     => 'No broadcaster bid, so Ligue 1 built its own platform. Does DTC actually pay?',
  'l2-league-pe-infrastructure'       => 'CVC turned league revenue into a PE asset. Now everyone wants the structure.',
  'l2-pl-exports-model'               => 'Leagues from Riyadh to MLS are copying the Premier League. Does the model travel?',
  'l2-spl-privatisation'              => 'PIF is selling down its Saudi clubs. Privatisation — or just repackaged control?',
  'l3-group-hq-arms-race'             => 'Multi-club groups are hiring 80-person HQ teams from outside football. Why?',
  'l3-mco-blowup-risk'                => '777 collapsed, Eagle is stressed. How many multi-club groups blow up next?',
  'l3-womens-clubs-systematic'        => 'Every big group now adds women\'s clubs by default. Do the economics stand alone?',
  'l4-non-control-minority-stake'     => 'Football stopped selling clubs. So what are owners actually selling?',
  'l4-family-offices-organised'       => 'Family-office money is turning institutional on football. What changes?',
  'l4-permanent-capital'              => 'Club ownership is a 20-year game. Why the money is moving to evergreen funds.',
  'l4-sports-tech-vc-matures'         => 'Sports-tech VC just crossed €1bn. Why specialists win and generalists overpay.',
  'l5-coach-staff-talent-ip'          => 'Hiring a manager now buys the whole backroom. Is coaching now M&A?',
  'l6-2027-pl-cycle-reset'            => 'Paramount lost the Premier League auction. So why might it still end up holding the rights?',
  'l6-club-as-media-company'          => 'Every top club now runs its own channel. Can they become real media businesses?',
  'l7-fanatics-vertical'              => 'Fanatics quietly owns football merch end-to-end. Who else is moving upstream?',
  'l7-front-of-shirt-multitier'       => 'Shirt sponsorship is being priced like digital ads. What breaks — and who wins?',
  'l8-llm-native-scouting'            => 'AI is rebuilding scouting, tagging and injury prediction at once. Who owns it?',
  'l9-premium-hospitality-boom'       => 'Premium seats now drive a fifth of matchday revenue. How far can clubs push it?',
  'l9-stadium-365-day-venue'          => 'Football’s top clubs are turning stadiums into 365-day venues. Does the model spread — or just widen the gap?',
  'macro-04-mena-second-wave'         => 'MENA moves from buying stars to building operations. Second wave — or overreach?',
  'macro-06-womens-football'          => 'Women\'s football is drawing institutional capital. Asset class — or still a bet?',
  'macro-07-ai-native-ops'            => 'A few clubs are rebuilding operations around AI. Does the org chart change shape?',
);
sub hook_or_dek { my ($a,$n)=@_; return defined $HOOK{$a->{slug}} ? $HOOK{$a->{slug}} : trunc($a->{dek}, $n||140); }

# ---------- Top Stories cards ----------
sub story_card {
  my ($a) = @_;
  my $pill = $a->{layer} ne '' ? '<span class="tag-pill">L'.$a->{layer}.'</span>' : '';
  my $theme = $a->{theme} ne '' ? '<span class="acard-cat" style="color:var(--ink-3);font-weight:500">'.esc($a->{theme}).'</span>' : '';
  my $meta = fmtdate($a->{date});
  $meta .= ' · '.$a->{read}.' min' if $a->{read} ne '';
  my $imgp = "assets/img/articles/".$a->{slug}.".jpg";
  my $iv = (-e $imgp) ? '?v='.fver($imgp) : '';
  my $media = (-e $imgp)
    ? '<div class="acard-media"><img src="/'.$imgp.$iv.'" alt="'.esc($a->{title}).'" loading="lazy"></div>'
    : '<div class="acard-media img-ph"><span>Image</span></div>';
  my $dek = ($a->{dek}//'') ne '' ? '<p class="acard-dek">'.esc(hook_or_dek($a,140)).'</p>'."\n      " : '';
  return
  '<a class="acard" href="'.esc($a->{url}).'">'."\n".
  '      <div class="acard-tags"><span class="acard-cat">'.esc(uc $a->{type}).'</span>'.$pill.$theme.'</div>'."\n".
  '      <div class="acard-title">'.esc($a->{title}).'</div>'."\n".
  '      '.$dek.$media."\n".
  '      <div class="acard-meta">'.$meta.'</div>'."\n".
  '    </a>';
}
# Top Stories — curated editorial pick (Barcelona in place of the 2027 PL piece).
my %liveBySlug = map { $_->{slug} => $_ } @live;
my @topSlugs = qw(l1-fifa-ffe-world-cup-sale macro-05b-sportainment-survive-2028 l3-barcelona-crisis-recovery macro-08-streaming-native-limits l5-coach-staff-talent-ip l8-data-led-underdogs l4-pif-phase-2 macro-01-trophy-to-operating);
my $top = join("\n    ", map { story_card($_) } grep { defined } map { $liveBySlug{$_} } @topSlugs);

# ---------- Overview removed — The Ledger is now the homepage (/) ----------
# (overview.html is retained in redesign/pages/ but no longer rendered)

# ---------- entities ----------
my @ents;
if ($cj =~ /"entities":\s*\[(.*?)\],\s*"briefings"/s) {
  my $b=$1;
  while ($b =~ /\{([^{}]*)\}/g) { my $o=$1; my %e;
    $e{slug}=$1 if $o=~/"slug":"([^"]*)"/;
    $e{name}=($o=~/"name":"([^"]*)"/)?$1:'';
    $e{layer}=($o=~/"layer":(\d+)/)?$1:'';
    $e{type}=($o=~/"entityType":"([^"]*)"/)?$1:'';
    $e{region}=($o=~/"region":"([^"]*)"/)?$1:'';
    $e{summary}=($o=~/"summary":"([^"]*)"/)?$1:'';
    push @ents,\%e if $e{slug};
  }
}
my %layerCount; $layerCount{$_->{layer}}++ for @ents;

my %LICO = (
  1=>'<path d="M4 8l8-4 8 4M6 8v8M10 8v8M14 8v8M18 8v8M4 18h16"/>',
  2=>'<path d="M7 4h10v3a5 5 0 01-10 0zM7 5H4v1a3 3 0 003 3M17 5h3v1a3 3 0 01-3 3M10 13v3M14 13v3M8 18h8"/>',
  3=>'<path d="M12 3l7 3v5c0 4-3 7-7 8-4-1-7-4-7-8V6z"/><path d="M9.5 12l1.7 1.7 3.3-3.4"/>',
  4=>'<ellipse cx="12" cy="6" rx="7" ry="2.4"/><path d="M5 6v5c0 1.3 3.1 2.4 7 2.4s7-1.1 7-2.4V6M5 11v5c0 1.3 3.1 2.4 7 2.4s7-1.1 7-2.4v-5"/>',
  5=>'<circle cx="9" cy="8" r="2.6"/><circle cx="16" cy="9" r="2"/><path d="M4.5 18c0-2.5 2-4.5 4.5-4.5s4.5 2 4.5 4.5M14.5 18c0-1.7.8-3.1 2.2-3.7"/>',
  6=>'<rect x="3" y="5" width="18" height="12" rx="1"/><path d="M9 20h6M12 17v3"/>',
  7=>'<path d="M4 9l8-5 8 5v9a1 1 0 01-1 1H5a1 1 0 01-1-1z"/><path d="M9 19v-6h6v6"/>',
  8=>'<path d="M8 8l-4 4 4 4M16 8l4 4-4 4M13 6l-2 12"/>',
  9=>'<ellipse cx="12" cy="9" rx="9" ry="4"/><path d="M3 9v5c0 2.2 4 4 9 4s9-1.8 9-4V9"/>',
  'S'=>'<rect x="3" y="6" width="18" height="12" rx="2"/><path d="M10.5 10l3.5 2-3.5 2z"/><path d="M8 21h8"/>',
);
my @SPORT = qw(kings-league baller-league icon-league the-soccer-tournament world-sevens-football);
my @LAYERS = (
  {disp=>'01',ico=>1,id=>1,title=>'Governing bodies',desc=>'The regulators and federations that set the rules of competition, governance, and national-team football.',feat=>[qw(fifa uefa afc fa saff)]},
  {disp=>'02',ico=>2,id=>2,title=>'Traditional leagues &amp; competitions',desc=>'The leagues and competitions where the game is played, fans are built, and rights are won.',feat=>[qw(premier-league la-liga serie-a bundesliga mls)],exclude=>[@SPORT]},
  {disp=>'02B',ico=>'S',id=>2,title=>'Sportainment leagues',desc=>'A parallel league tier built around non-traditional competition formats — typically 6- or 7-a-side.',feat=>[@SPORT],only=>[@SPORT]},
  {disp=>'03',ico=>3,id=>3,title=>'Clubs &amp; multi-club ownership',desc=>'The clubs at the center of the system and the ownership groups building portfolios.',feat=>[qw(city-football-group fsg blueco ineos-sport red-bull)]},
  {disp=>'04',ico=>4,id=>4,title=>'Capital — sovereign, PE, family, debt',desc=>'The capital providers funding growth, acquisitions, infrastructure, and innovation.',feat=>[qw(pif apollo cvc silver-lake oaktree)]},
  {disp=>'05',ico=>5,id=>5,title=>'Agencies &amp; representation',desc=>'Agents and agencies representing players, managers, and clubs in the global market.',feat=>[qw(caa-stellar img wasserman gestifute roc-nation-sports)]},
  {disp=>'06',ico=>6,id=>6,title=>'Media &amp; broadcasting',desc=>'Broadcasters and streaming platforms distributing football to billions of fans.',feat=>[qw(amazon dazn bein-sports tnt-sports netflix)]},
  {disp=>'07',ico=>7,id=>7,title=>'Commercial — kit, sponsor, retail',desc=>'Brands and platforms powering commercial revenues and fan engagement.',feat=>[qw(nike adidas emirates puma qatar-airways)]},
  {disp=>'08',ico=>8,id=>8,title=>'Football-tech, data &amp; performance',desc=>'Technology and data companies driving performance, operations, and insights.',feat=>[qw(catapult stats-perform statsbomb hudl genius-sports)]},
  {disp=>'09',ico=>9,id=>9,title=>'Stadium, matchday &amp; fan experience',desc=>'Stadium operators, venues, and platforms enhancing the fan and matchday experience.',feat=>[qw(aeg asm-global populous legends oak-view-group)]},
);
my %entName; $entName{$_->{slug}}=$_->{name} for @ents;
my %entByLayer; push @{$entByLayer{$_->{layer}}}, $_ for @ents;
sub mono { my ($n)=@_; my @w = grep {length} split /[^A-Za-z0-9]+/, ($n//''); return @w>=2 ? uc(substr($w[0],0,1).substr($w[1],0,1)) : uc(substr(($w[0]//'?'),0,2)); }
# Logo file for a slug — prefers PNG, falls back to SVG (browsers render SVG in <img>). '' if none.
sub logo_path { my ($s)=@_; for my $x ("assets/img/logos/$s.png","assets/img/logos/$s.svg") { return $x if -e $x; } return ''; }
sub ent_chip {
  my ($e)=@_; my $s=$e->{slug}; my $p=logo_path($s);
  my $vis = ($p) ? '<span class="ent-chip-logo"><img src="/'.$p.'" alt="" loading="lazy"></span>'
                    : '<span class="ent-chip-mono">'.mono($e->{name}).'</span>';
  return '<a class="ent-chip" href="/entities/'.$s.'.html">'.$vis.'<span class="ent-chip-name">'.esc($e->{name}).'</span></a>';
}
sub layer_row {
  my ($L)=@_;
  my %featSet = map {$_=>1} @{$L->{feat}};
  my $flog = join('', map { my $s=$_; my $p=logo_path($s); my $nm=esc($entName{$s}//$s);
    ($p)?'<a class="layer-logo-lnk" href="/entities/'.$s.'.html" aria-label="'.$nm.'"><img class="layer-logo" src="/'.$p.'" alt="'.$nm.'" loading="lazy"></a>':'' } @{$L->{feat}});
  my @all;
  if ($L->{only}) { my %o=map{$_=>1}@{$L->{only}}; @all = grep { $o{$_->{slug}} } @ents; }
  else { my %x = $L->{exclude} ? (map{$_=>1}@{$L->{exclude}}) : (); @all = grep { $_->{layer} eq $L->{id} && !$x{$_->{slug}} } @ents; }
  @all = grep { !$featSet{$_->{slug}} } @all;   # expand shows only entities NOT already on the front
  @all = sort { lc($a->{name}//'') cmp lc($b->{name}//'') } @all;
  my $more = @all ? '<button class="layer-more" type="button" aria-expanded="false">More <span class="arw">→</span></button>' : '';
  my $expand = @all ? "\n".'      <div class="layer-expand">'."\n".'        '.join("\n        ", map { ent_chip($_) } @all)."\n".'      </div>' : '';
  return
  '<div class="layer-row" data-layer="'.$L->{disp}.'">'."\n".
  '      <div class="layer-main">'."\n".
  '        <span class="layer-badge"><span class="layer-ico"><svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.3">'.$LICO{$L->{ico}}.'</svg></span><b>'.$L->{disp}.'</b></span>'."\n".
  '        <div class="layer-info"><div class="layer-title">'.$L->{title}.'</div><div class="layer-desc">'.$L->{desc}.'</div></div>'."\n".
  '        <div class="layer-logos">'.$flog.'</div>'."\n".
  '        '.$more."\n".
  '      </div>'.$expand."\n".
  '    </div>';
}
# The standalone /ecosystem page was merged into the Entities directory (now
# labelled "Ecosystem"); @LAYERS/layer_row retained above but no longer rendered.

# ============================================================
#  THE LEDGER — landing
# ============================================================
sub trunc { my ($s,$n)=@_; $s//=''; return $s if length($s)<=$n; my $c=substr($s,0,$n); $c=~s/\s+\S*$//; return $c.'…'; }
# type slug + display
my %TYSLUG = ('Macro'=>'macro','Trend'=>'trend','Case study'=>'case');
my %TYDISP = ('Macro'=>'Macro','Trend'=>'Trend','Case study'=>'Case Study');
# overline: returns ($TYPE, $REST) — REST = "Ln · " (if layer) + THEME, uppercased
sub ov_parts {
  my ($a)=@_;
  return ('PROFILE','') if $a->{is_person};   # people cards show just "PROFILE", no layer suffix
  my $type = uc($a->{type});
  my $rest = '';
  $rest .= 'L'.$a->{layer}.' · ' if defined $a->{layer} && $a->{layer} ne '';
  $rest .= uc($a->{theme}) if $a->{theme} ne '';
  return ($type, $rest);
}
sub art_meta { my ($a)=@_; my $m=fmtdate($a->{date})||'In production'; $m.=' · '.$a->{read}.' min read' if $a->{read} ne ''; return $m; }
sub art_thumb {
  my ($a,$cls)=@_; my $p="assets/img/articles/".$a->{slug}.".jpg";
  my $v = $a->{is_person} ? '?v=4' : ((-e $p) ? '?v='.fver($p) : '');   # bust stale caches (persons pinned at v4)
  return (-e $p) ? '<div class="'.$cls.'"><img src="/'.$p.$v.'" alt="" loading="lazy"></div>'
                 : '<div class="'.$cls.' img-ph"><span>Image</span></div>';
}
my %bySlug; $bySlug{$_->{slug}}=$_ for @arts;
# David Beckham — a People profile now promoted to a live article; defined here so it
# can be an Editor's Selection feature (the same record is reused in @PEOPLE below).
my $beckham = {slug=>'profile-david-beckham', name=>'David Beckham', blurb=>'From No. 7 to a company.', title=>'How David Beckham became a business, not just a brand.', type=>'Profile', theme=>'', layer=>'', date=>'2026-08-14', read=>9, status=>'live', featured=>0, is_person=>1, url=>'/posts/profile-david-beckham.html', dek=>'The headline says a former footballer became a billionaire. The more useful story is how.'};
$bySlug{'profile-david-beckham'} = $beckham;
# Nasser Al-Khelaïfi — a People profile promoted to a live article and This Week lead.
my $nasser = {slug=>'profile-nasser-al-khelaifi', name=>'Nasser Al-Khelaïfi', blurb=>'The operator at the centre.', title=>'The Chairman of Everything.', type=>'Profile', theme=>'', layer=>'', date=>'2026-09-05', read=>8, status=>'live', featured=>0, is_person=>1, url=>'/posts/profile-nasser-al-khelaifi.html', dek=>"He owns none of it — a manager who turned a brief to run a state's clubs and broadcaster into seats inside the institutions that govern the game."};
$bySlug{'profile-nasser-al-khelaifi'} = $nasser;
# Gary Neville — a People profile promoted to a live article and This Week card.
my $neville = {slug=>'profile-gary-neville', name=>'Gary Neville', blurb=>'The analyst the market keeps buying.', title=>'Five buyers for one voice.', type=>'Profile', theme=>'', layer=>'', date=>'2026-09-12', read=>9, status=>'live', featured=>0, is_person=>1, url=>'/posts/profile-gary-neville.html', dek=>"His club, hotels and university all lose money. The one asset the market keeps buying is his voice \xE2\x80\x94 priced five times over by five different buyers."};
$bySlug{'profile-gary-neville'} = $neville;
# Fabrizio Romano — People profile promoted to a live article and This Week lead.
my $fabrizio = {slug=>'profile-fabrizio-romano', name=>'Fabrizio Romano', blurb=>'The new power in football media.', title=>"The individual who became football's most powerful newsroom.", type=>'Profile', theme=>'', layer=>'', date=>'2026-10-04', read=>8, status=>'live', featured=>0, is_person=>1, url=>'/posts/profile-fabrizio-romano.html', author=>'Marcus Puhalj', author_url=>'https://www.linkedin.com/in/marcus-puhalj-47706a385/', author_img=>'assets/img/authors/marcus-puhalj.jpg', dek=>"Seven years earning the trust of agents and players became 'Here We Go' \xE2\x80\x94 a contact book turned into football's most powerful one-man newsroom."};
$bySlug{'profile-fabrizio-romano'} = $fabrizio;
# Jorge Mendes — People profile, live; a var so it can be a This Week card.
my $mendes = {slug=>'profile-jorge-mendes', name=>'Jorge Mendes', blurb=>'The agent who became a network.', title=>"Jorge Mendes stopped negotiating for Ronaldo. The network kept growing.", type=>'Profile', theme=>'', layer=>'', date=>'2026-10-04', read=>6, status=>'live', featured=>0, is_person=>1, url=>'/posts/profile-jorge-mendes.html', author=>'Anthony Raad', author_url=>'https://www.linkedin.com/in/anthony-raad/', author_img=>'assets/img/authors/anthony-raad.jpg', dek=>"For two decades Jorge Mendes was defined by one client. When Ronaldo left in 2022 the business didn't shrink \xE2\x80\x94 what he built was never a client list but a network with a seat on more than one side of the deal."};
$bySlug{'profile-jorge-mendes'} = $mendes;
# Rio Ferdinand — People profile, live; a var so it can be a This Week card.
my $rio = {slug=>'profile-rio-ferdinand', name=>'Rio Ferdinand', blurb=>'The pundit who took his audience with him.', title=>'Rio Ferdinand gave up his TV seat. His audience came with him.', type=>'Profile', theme=>'', layer=>'', date=>'2026-10-23', read=>6, status=>'live', featured=>0, is_person=>1, url=>'/posts/profile-rio-ferdinand.html', author=>'Anthony Raad', author_url=>'https://www.linkedin.com/in/anthony-raad/', author_img=>'assets/img/authors/anthony-raad.jpg', dek=>"In 2025 he left TNT Sports for his own channel after sixteen years building it. The companies are growing fast \xE2\x80\x94 the open question is whether anyone will ever pay for them."};
$bySlug{'profile-rio-ferdinand'} = $rio;
# Cristiano Ronaldo — profile promoted from in-production to a live article; a var so it can be a This Week card.
my $ronaldo = {slug=>'profile-cristiano-ronaldo', name=>'Cristiano Ronaldo', blurb=>'Redefining leverage on and off the pitch.', title=>"Cristiano Ronaldo's football-to-business evolution. Where does his name go next?", type=>'Profile', theme=>'', layer=>'', date=>'2026-10-24', read=>7, status=>'live', featured=>0, is_person=>1, url=>'/posts/profile-cristiano-ronaldo.html', author=>'Ali Ahmed', author_url=>'https://www.linkedin.com/in/ali-ahmed-423892196/', author_img=>'assets/img/authors/ali-ahmed.jpg', dek=>"Ronaldo went from player to the world's most marketable athlete to a business owner \xE2\x80\x94 carried through each stage by the same asset: an audience that follows him everywhere. For years companies paid to borrow it; now he builds things he owns."};
$bySlug{'profile-cristiano-ronaldo'} = $ronaldo;
my $kang = {slug=>'profile-michele-kang', name=>'Michele Kang', blurb=>'Building a women-only football group.', title=>'Michele Kang', type=>'Profile', theme=>'', layer=>'', date=>'2026-11-13', read=>7, status=>'live', featured=>0, is_person=>1, url=>'/posts/profile-michele-kang.html', author=>'Marcus Puhalj', author_url=>'https://www.linkedin.com/in/marcus-puhalj-47706a385/', author_img=>'assets/img/authors/marcus-puhalj.jpg', dek=>"How Michele Kang is building Kynisca, a women-only football group spanning the Washington Spirit, OL Lyonnes and London City Lionesses, and what her model means for the economics of the women's game."};
$bySlug{'profile-michele-kang'} = $kang;
# Khaldoon Al Mubarak — People profile promoted to a live article (author Marcus Puhalj).
my $khaldoon = {slug=>'profile-khaldoon-al-mubarak', name=>'Khaldoon Al Mubarak', blurb=>"Abu Dhabi's link to world football.", title=>"Khaldoon Al Mubarak built Abu Dhabi's football empire. Now it faces its biggest test.", type=>'Profile', theme=>'', layer=>'', date=>'2026-11-27', read=>8, status=>'live', featured=>0, is_person=>1, url=>'/posts/profile-khaldoon-al-mubarak.html', author=>'Marcus Puhalj', author_url=>'https://www.linkedin.com/in/marcus-puhalj-47706a385/', author_img=>'assets/img/authors/marcus-puhalj.jpg', dek=>"Chairman of Manchester City and City Football Group, and chief executive of Mubadala: Khaldoon Al Mubarak is Abu Dhabi's link to the football world. The verdict against City now tests the network he built."};
$bySlug{'profile-khaldoon-al-mubarak'} = $khaldoon;
# Joan Laporta — People profile promoted to a live article and This Week lead (author Ali Ahmed).
my $laporta = {slug=>'profile-joan-laporta', name=>'Joan Laporta', blurb=>"Barcelona\xE2\x80\x99s second recovery.", title=>"Joan Laporta built Barcelona\xE2\x80\x99s golden era once. His second recovery runs through Camp Nou.", type=>'Profile', theme=>'', layer=>'', date=>'2026-12-12', read=>9, status=>'live', featured=>0, is_person=>1, url=>'/posts/profile-joan-laporta.html', author=>'Ali Ahmed', author_url=>'https://www.linkedin.com/in/ali-ahmed-423892196/', author_img=>'assets/img/authors/ali-ahmed.jpg', dek=>"In his first presidency he tripled Barcelona\xE2\x80\x99s revenue and hired Pep Guardiola. Back since 2021 and re-elected in March 2026 with 68% of the vote, he has brought the wage bill under control and revenue above \xE2\x82\xAC1bn, by selling future income and borrowing against a stadium that is only half built."};
$bySlug{'profile-joan-laporta'} = $laporta;
# Truncate to the last full sentence within ~n chars (clean, no mid-sentence cut).
sub dek_sentence { my ($s,$n)=@_; $s//=''; $n||=170; return $s if length($s)<=$n; my $c=substr($s,0,$n+12); return $1 if $c =~ /^(.*[.!?])(?:\s|$)/s; $c=substr($s,0,$n); $c=~s/\s+\S*$//; return $c.'…'; }

# --- Editor's Selection (This Week lead + two cards) ---
sub es_tag { my ($a)=@_; return $a->{theme} ne '' ? uc($a->{theme}) : uc($a->{type}); }
my $lead = $bySlug{'l8-ai-archetypes'} // $bySlug{'profile-joan-laporta'} // $live[0];
my @featured = grep { $_->{slug} ne $lead->{slug} }
               grep { $bySlug{$_->{slug}} }
               map  { $bySlug{$_} } qw(l1-wrexham-story wsl-said-no-to-betting);
my $lp = "assets/img/articles/".$lead->{slug}."-lead.jpg";   # use a curated lead image if one exists
$lp = "assets/img/articles/".$lead->{slug}.".jpg" unless -e $lp;
my $lead_img = (-e $lp) ? "/".$lp."?v=".fver($lp) : "/assets/img/articles/macro-01-lead.jpg";
# Series marker "(Part N)" moves from the lead TITLE to the eyebrow TAG, so the
# headline stays clean in the narrow Editor's Selection column instead of spilling
# an orphan line. The parenthetical still rides in the article h1 and the feed row.
my $lead_title_disp = $lead->{title};
my $lead_tag_disp   = es_tag($lead);
if ($lead_title_disp =~ s/\s*\((Part\s*\d+)\)\s*$//i) { $lead_tag_disp .= ' · '.uc($1); }
my $lead_html =
  '<a class="es-lead2" href="'.esc($lead->{url}).'">'.
    '<div class="es-lead2-media"><span class="es-lead2-badge">Editor\'s Selection</span><img src="'.$lead_img.'" alt="" loading="lazy"></div>'.
    '<div class="es-lead2-body">'.
      '<div class="es-lead2-tag">'.esc($lead_tag_disp).'</div>'.
      '<h2 class="es-lead2-title">'.esc($lead_title_disp).'</h2>'.
      '<p class="es-lead2-dek">'.esc(dek_sentence($lead->{dek},240)).'</p>'.
      '<div class="es-lead2-cta"><span class="es-lead2-meta">'.art_meta($lead).'</span><span class="link-arw">Read article <span class="arw">→</span></span></div>'.
    '</div>'.
  '</a>';
my $cards_html = join('', map {
  my $a=$_;
  '<a class="es-card" href="'.esc($a->{url}).'">'.
    art_thumb($a,'es-card-thumb').
    '<div class="es-card-body">'.
      '<div class="es-card-tag">'.esc(es_tag($a)).'</div>'.
      '<div class="es-card-title">'.esc($a->{title}).'</div>'.
      '<p class="es-card-dek">'.esc(hook_or_dek($a,160)).'</p>'.
      '<div class="es-card-meta">'.art_meta($a).'</div>'.
    '</div>'.
  '</a>'
} @featured);
my $editors = $lead_html.'<div class="es-cards">'.$cards_html.'</div>';

# --- From the Record (newest issue's stories, for the This Week sidebar) ---
my @MON3 = qw(Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec);
my ($rec_range,$rec_items,$rec_url) = ('','','/record');
{
  my @rb;
  if ($cj =~ /"briefings":\s*\[(.*?)\]\s*\}/s) { my $blk=$1;
    while ($blk =~ /\{([^{}]*)\}/g) { my $o=$1; my %r;
      $r{date}=($o=~/"date":"([^"]*)"/)?$1:''; $r{url}=($o=~/"url":"([^"]*)"/)?$1:'';
      push @rb,\%r if $r{url};
    }
  }
  my ($newest) = sort { ($b->{date}||'') cmp ($a->{date}||'') } @rb;
  if ($newest) {
    $rec_url = $newest->{url};
    my $file = (split m{/}, $newest->{url})[-1]; (my $slug=$file)=~s/\.html$//;
    # week range ending on the issue date
    if ($newest->{date} =~ /^(\d+)-(\d+)-(\d+)$/) {
      my ($Y,$M,$D)=($1,$2,$3);
      require Time::Local;
      my @s = localtime(Time::Local::timelocal(0,0,12,$D,$M-1,$Y) - 6*86400);
      $rec_range = ($s[4]==$M-1) ? sprintf('%d–%d %s',$s[3],$D,$MON3[$M-1])
                                 : sprintf('%d %s – %d %s',$s[3],$MON3[$s[4]],$D,$MON3[$M-1]);
    }
    my $src = "redesign/src-briefing/$file";
    if (-e $src) { my $raw=slurp($src); my $n=0;
      # Iterate story articles: headline + a one-sentence summary (first sentence
      # of the story body) so the sidebar explains what each item is about.
      while ($raw =~ /<article[^>]*class="story"[^>]*>(.*?)<\/article>/gs) {
        my $sbody = $1; $n++;
        my ($h) = $sbody =~ /<h2 class="story-headline">(.*?)<\/h2>/s;
        $h //= ''; $h=~s/<[^>]+>//g; $h=~s/\s+/ /g; $h=~s/^\s+|\s+$//g;
        my ($p) = $sbody =~ /<p>(.*?)<\/p>/s;
        my $sum = $p // ''; $sum=~s/<[^>]+>//g; $sum=~s/&[a-z#0-9]+;/ /gi; $sum=~s/\s+/ /g; $sum=~s/^\s+|\s+$//g;
        $sum = $1 if $sum =~ /^(.*?[.!?])(?:\s|$)/;   # trim to the first sentence
        my $hf = $h; $hf = $1 if $h =~ /^(.*?[.!?])(?:\s|$)/;   # sidebar shows the lead sentence only
        $rec_items .= '<li class="rec-item"><a href="'.esc($newest->{url}).'#story'.$n.'"><span class="rec-num">'.sprintf('%02d',$n).'</span><span class="rec-mid"><span class="rec-headline">'.esc($hf).'</span><span class="rec-more">More details <span class="rec-go" aria-hidden="true">→</span></span></span></a></li>';
        last if $n>=6;
      }
    }
  }
}

# --- Type pills (with counts) ---
my %tycount; $tycount{$_->{type}}++ for @arts;
my $type_pills = join("\n          ", map {
  '<button class="fr-pill" type="button" data-type="'.$TYSLUG{$_}.'">'.$TYDISP{$_}.' ('.($tycount{$_}||0).')</button>'
} ('Macro','Trend','Case study'));

# --- Filter layers 01–09 ---
my @FL = ([1,'Governance'],[2,'Leagues'],[3,'Clubs/MCO'],[4,'Capital'],[5,'Agencies'],[6,'Media'],[7,'Commercial'],[8,'Football-tech'],[9,'Stadium/Fan']);
my $filter_layers = join("\n          ", map {
  my ($n,$nm)=@$_;
  '<button class="fr-layer" type="button" data-layer="'.$n.'" aria-pressed="false"><span class="fr-layer-ico"><svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.4">'.$LICO{$n}.'</svg></span><span class="fr-layer-num">'.sprintf('%02d',$n).'</span> '.$nm.'</button>'
} @FL);

# --- Explore the Nine Layers (homepage carousel: tabs + per-layer panel) ---
my %LAYER_TAG = (
  1=>'Who makes the rules — and who holds the power.',
  2=>'Where the game is played and the rights are won.',
  3=>'The clubs, and the groups that own them.',
  4=>'The capital funding the modern game.',
  5=>'The agents and agencies moving the market.',
  6=>'Who broadcasts football — and on what terms.',
  7=>'Kit, sponsorship, retail and the fan economy.',
  8=>'Data, performance and the football-tech stack.',
  9=>'Stadiums, matchday and the fan experience.',
);
# Nine-layer article card in one of three editorial forms (standard / stacked /
# split) so each row reads as editorial rhythm, not a uniform grid (PDF §10).
sub nl_card {
  my ($a,$v,$wide) = @_; $v ||= 'standard';
  my $pill = $a->{layer} ne '' ? '<span class="tag-pill">L'.$a->{layer}.'</span>' : '';
  my $theme = $a->{theme} ne '' ? '<span class="acard-cat" style="color:var(--ink-3);font-weight:500">'.esc($a->{theme}).'</span>' : '';
  my $meta = fmtdate($a->{date}); $meta .= ' · '.$a->{read}.' min' if $a->{read} ne '';
  my $imgp = "assets/img/articles/".$a->{slug}.".jpg";
  my $iv = (-e $imgp) ? '?v='.fver($imgp) : '';
  my $mcls = $wide ? 'acard-media acard-media--wide' : 'acard-media';
  my $media = (-e $imgp)
    ? '<div class="'.$mcls.'"><img src="/'.$imgp.$iv.'" alt="'.esc($a->{title}).'" loading="lazy"></div>'
    : '<div class="'.$mcls.' img-ph"><span>Image</span></div>';
  my $dek   = ($a->{dek}//'') ne '' ? '<p class="acard-dek">'.esc(hook_or_dek($a,150)).'</p>' : '';
  my $prodt = ($a->{status}//'') eq 'prod' ? '<span class="acard-prodtag">In production</span>' : '';
  my $tags  = '<div class="acard-tags"><span class="acard-cat">'.esc(uc $a->{type}).'</span>'.$pill.$theme.$prodt.'</div>';
  my $title = '<div class="acard-title">'.esc($a->{title}).'</div>';
  my $read  = ($a->{read}//'') ne '' ? $a->{read}.' min read' : fmtdate($a->{date});
  my $foot  = '<div class="acard-foot"><span class="acard-meta">'.esc($read).'</span>'.
              '<span class="acard-bm"><svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5"><path d="M6 4h12v16l-6-4-6 4z"/></svg></span></div>';
  if ($v eq 'split') {
    return '<a class="acard acard--split" href="'.esc($a->{url}).'">'.$media.
           '<div class="acard-splitbody">'.$tags.$title.$dek.$foot.'</div></a>';
  }
  return '<a class="acard acard--stacked" href="'.esc($a->{url}).'">'.$media.$tags.$title.$dek.$foot.'</a>';
}
my @VARSEQ = ('split','stacked','split');
# Per-slug card-form overrides — for images whose important content (a wordmark,
# a logo, centred text) the cropping "split" (portrait) form would cut. Value is
# the forced form; %NL_WIDE additionally shows the image in a wide 16:9 box so a
# full-width logo is never side-cropped (e.g. the "PIF … INVESTMENT FUND" lockup).
my %NL_FORM = (
  'l4-pif-phase-2'               => 'stacked',   # wide wordmark (see %NL_WIDE)
  'l1-fifa-mega-events'          => 'stacked',   # landscape photo — image-top, not portrait split
  'l2-league-pe-infrastructure'  => 'stacked',
  'l3-barcelona-crisis-recovery' => 'stacked',
  'l6-bein-mena-fragmentation'   => 'stacked',
);
my %NL_WIDE = ('l4-pif-phase-2' => 1);
my (@nl_tabs, @nl_panels);
for my $L (@FL) {
  my ($n,$nm) = @$L; my $on = ($n==1) ? ' on' : '';
  push @nl_tabs, '<button class="nl-tab'.$on.'" type="button" data-layer="'.$n.'"><span class="nl-tab-num">'.sprintf('%02d',$n).'</span> '.esc(uc($nm)).'</button>';
  my @la = grep { ($_->{layer}//'') eq $n && !$_->{is_person} } @arts;
  # live pieces first (so the linked macros displace in-production stubs), then newest
  @la = sort { (($b->{status} eq 'live') <=> ($a->{status} eq 'live')) || (($b->{date}||'') cmp ($a->{date}||'')) } @la;
  @la = @la[0..2] if @la>3;
  my $cards = @la
    ? join('', map { my $s=$la[$_]{slug}; nl_card($la[$_], $NL_FORM{$s} || $VARSEQ[($_ + $n - 1) % 3], $NL_WIDE{$s}) } 0..$#la)
    : '<div class="nl-empty">Analysis for this layer is in production.</div>';
  my $intro = '<div class="nl-intro">'.
    '<div class="nl-intro-num">'.sprintf('%02d',$n).'</div>'.
    '<div class="nl-intro-name">'.esc(uc($nm)).'</div>'.
    '<p class="nl-intro-tag">'.esc($LAYER_TAG{$n}//'').'</p>'.
    '<button class="nl-explore" type="button" data-layer="'.$n.'">Explore this layer <span class="arw">&#8594;</span></button>'.
    '</div>';
  # clipped "peek" of the next layer at the right edge (PDF §11)
  my ($nn,$nnm) = @{ $FL[ $n % scalar(@FL) ] };
  my $peek = '<button class="nl-peek" type="button" aria-label="Next layer: '.esc($nnm).'">'.
    '<div class="nl-intro-num">'.sprintf('%02d',$nn).'</div>'.
    '<div class="nl-intro-name">'.esc(uc($nnm)).'</div>'.
    '<p class="nl-intro-tag">'.esc($LAYER_TAG{$nn}//'').'</p></button>';
  push @nl_panels, '<div class="nl-panel'.$on.'" data-layer="'.$n.'"><div class="nl-row">'.$intro.$cards.$peek.'</div></div>';
}
my $nl_tabs_html = join("\n          ", @nl_tabs);
my $nl_panels_html = join("\n        ", @nl_panels);
my $nl_dots_html = join('', map {
  '<button class="nl-dot'.($_==0?' on':'').'" type="button" data-i="'.$_.'" aria-label="'.esc($FL[$_][1]).'"></button>'
} 0..$#FL);

# --- The People Shaping the Game (WIP profiles) ---
# Rendered as a carousel above the feed, injected into the feed as type=Profile /
# layer=people rows, and filterable via the new "People" layer chip. All three are
# in-production, so each carries the "In production" tag and links to a stub page.
my @PEOPLE = (
  $laporta,
  $khaldoon,
  $kang,
  $ronaldo,
  $beckham,
  $fabrizio,
  $mendes,
  $nasser,
  $neville,
  $rio,
  {slug=>'profile-florentino-perez', name=>'Florentino Pérez', blurb=>'The blueprint for running a club as a business.', title=>'How Florentino Pérez laid the blueprint for the modern football club.', type=>'Profile', theme=>'', layer=>'', date=>'2026-09-19', read=>10, status=>'live', featured=>0, is_person=>1, url=>'/posts/profile-florentino-perez.html', dek=>"Real Madrid was over \xE2\x82\xAC250m in debt when Florentino P\xC3\xA9rez first won the presidency. Today it is football's richest club, and its financial model has become the template."},
);
my %OBJPOS = ('profile-joan-laporta'=>'50% 20%', 'profile-khaldoon-al-mubarak'=>'50% 24%', 'profile-michele-kang'=>'50% 32%', 'profile-cristiano-ronaldo'=>'50% 18%', 'profile-david-beckham'=>'50% 18%', 'profile-fabrizio-romano'=>'50% 20%', 'profile-jorge-mendes'=>'50% 20%', 'profile-nasser-al-khelaifi'=>'50% 22%', 'profile-florentino-perez'=>'50% 25%', 'profile-rio-ferdinand'=>'50% 20%');
# Full-image profile card (one continuous photograph, deep-green gradient, text
# over the photo) — the approved profile-card treatment, per PDF §15.
sub person_card {
  my ($p)=@_;
  my $imgp = "assets/img/articles/".$p->{slug}.".jpg";
  my $op = $OBJPOS{$p->{slug}} // '50% 18%';
  my $bg = (-e $imgp) ? '<div class="person-bg"><img src="/'.$imgp.'?v=4" alt="'.esc($p->{name}).'" style="object-position:'.$op.'" loading="lazy"></div>' : '';
  my $meta = fmtdate($p->{date}); $meta .= ' · '.$p->{read}.' min read' if ($p->{read}//'') ne '';
  my $wip = ($p->{status}//'') eq 'prod';   # profile without a published article yet
  return
  '<a class="person-card'.($wip?' person-card--wip':'').'" href="'.esc($p->{url}).'">'.$bg.
    '<div class="person-tags"><span class="person-pill">Profile</span>'.($wip?'<span class="person-wip">In production</span>':'').'</div>'.
    '<div class="person-body">'.
      '<h3 class="person-name">'.esc($p->{name}).'</h3>'.
      '<p class="person-desc">'.esc($p->{blurb}//$p->{title}).'</p>'.
      '<div class="person-meta">'.$meta.'</div>'.
    '</div></a>';
}
# Live profiles first, in-production ones last (stable — keeps each group's order).
my $people_cards = join('', map { person_card($_) }
  sort { (($b->{status} eq 'live') <=> ($a->{status} eq 'live')) } @PEOPLE);
my $people_section = <<"HTML";
<section class="wrap people-sec hpframe">
  <div class="sec-head people-head">
    <div>
      <span class="overline overline--rule overline--green">People Shaping the Game</span>
      <p class="people-sub">The operators, investors and influencers redefining football.</p>
    </div>
    <div class="people-headnav">
      <a class="link-arw people-viewall" href="#feedSection" id="peopleViewAll">View all profiles <span class="arw">&#8594;</span></a>
      <div class="nl-nav">
        <button class="nl-arrow" id="peoplePrev" type="button" aria-label="Previous"><svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><path d="M15 6l-6 6 6 6"/></svg></button>
        <button class="nl-arrow" id="peopleNext" type="button" aria-label="Next"><svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><path d="M9 6l6 6-6 6"/></svg></button>
      </div>
    </div>
  </div>
  <div class="people-viewport">
    <div class="people-track" id="peopleTrack">
      $people_cards
    </div>
  </div>
</section>
HTML

# "People" chip appended to the layer filter list (no number — it is not a numbered layer)
$filter_layers .= "\n          ".'<button class="fr-layer fr-layer--people" type="button" data-layer="people" aria-pressed="false"><span class="fr-layer-ico"><svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.4"><circle cx="9" cy="8" r="3"/><circle cx="17" cy="9" r="2.2"/><path d="M4 19c0-2.8 2.2-5 5-5s5 2.2 5 5M15 19c0-1.9.9-3.4 2.4-4"/></svg></span><span class="fr-layer-num"></span> People</button>';

# --- Feed rows: articles first (dated desc), then the in-production people profiles at the end ---
# People profiles are merged into the feed and sorted with everything else by date,
# so a newly published profile can lead the feed like any other article.
my @feed = sort { ($b->{date}||'') cmp ($a->{date}||'') } (@arts, @PEOPLE);
my $bookmark_svg = '<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5"><path d="M6 4h12v16l-6-4-6 4z"/></svg>';
# Full-text search string for a feed row: title + dek + stripped article body,
# so the Ledger search matches keywords anywhere in the piece (e.g. "Brighton").
sub search_text {
  my ($a) = @_;
  my $txt = ($a->{title}//'').' '.($a->{dek}//'');
  my $src = "redesign/src-posts/".$a->{slug}.".html";
  if (-e $src) {
    my $raw = slurp($src);
    if ($raw =~ /<div class="article-body">(.*?)(?:<aside class="signals"|<\/article>)/s) {
      my $body = $1;
      $body =~ s/<[^>]+>/ /g;      # strip tags
      $body =~ s/&[a-z#0-9]+;/ /g; # strip entities
      $txt .= ' '.$body;
    }
  }
  $txt = lc $txt; $txt =~ s/\s+/ /g; $txt =~ s/^\s+|\s+$//g;
  return $txt;
}
my $feed_rows = join("\n        ", map {
  my $a=$_; my ($t,$r)=ov_parts($a);
  my $prodtag = $a->{status} eq 'prod' ? '<span class="feed-prodtag">In production</span>' : '';
  '<article class="feed-row'.($a->{status} eq 'prod' ? ' is-prod':'').'" data-type="'.($a->{is_person} ? 'profile' : ($TYSLUG{$a->{type}}||'')).'" data-layer="'.($a->{is_person} ? 'people' : ($a->{layer}//'')).'" data-status="'.esc($a->{status}).'" data-search="'.esc(search_text($a)).'">'."\n".
  '          <a class="feed-thumb-lnk" href="'.esc($a->{url}).'" aria-label="'.esc($a->{title}).'" tabindex="-1">'.art_thumb($a,'feed-thumb').'</a>'."\n".
  '          <div class="feed-body">'."\n".
  '            <div class="feed-ol"><b>'.esc($t).'</b>'.($r?' '.esc($r):'').$prodtag.'</div>'."\n".
  '            <a class="feed-title" href="'.esc($a->{url}).'">'.esc($a->{title}).'</a>'."\n".
  '            <p class="feed-excerpt">'.esc(hook_or_dek($a,180)).'</p>'."\n".
  '          </div>'."\n".
  '          <div class="feed-side">'."\n".
  '            <div class="feed-meta">'.art_meta($a).'</div>'."\n".
  '            <button class="feed-bookmark" type="button" aria-label="Save article" aria-pressed="false">'.$bookmark_svg.'</button>'."\n".
  '          </div>'."\n".
  '        </article>'
} @feed);

my $lg = slurp("redesign/pages/ledger.html");
$lg =~ s/\{\{EDITORS\}\}/$editors/;
$lg =~ s/\{\{RECORD_RANGE\}\}/$rec_range/;
$lg =~ s/\{\{RECORD_ITEMS\}\}/$rec_items/;
$lg =~ s/\{\{RECORD_URL\}\}/$rec_url/;
$lg =~ s/\{\{NINE_TABS\}\}/          $nl_tabs_html/;
$lg =~ s/\{\{NINE_PANELS\}\}/        $nl_panels_html/;
$lg =~ s/\{\{NINE_DOTS\}\}/$nl_dots_html/;
$lg =~ s/\{\{PEOPLE\}\}/$people_section/;
$lg =~ s/\{\{TYPE_PILLS\}\}/          $type_pills/;
$lg =~ s/\{\{FILTER_LAYERS\}\}/          $filter_layers/;
$lg =~ s/\{\{FEED_TOTAL\}\}/scalar(@feed)/ge;
$lg =~ s/\{\{FEED_ROWS\}\}/        $feed_rows/;
render_page(out=>"index.html", active=>"ledger",
  title=>"The Football Ledger — The Business of Football",
  desc=>"The Football Ledger — editorial analysis of the moves redrawing football's business: ownership, capital, media rights, and operating shifts. This week's picks, the nine-layer map, and the full searchable archive.",
  canonical=>"/", body=>$lg);

# ============================================================
#  THE LEDGER — article detail (reskin live posts + stub prod)
# ============================================================
# Key takeaways are editorial. Seeded here per-slug; box renders only when present.
# macro-08 takeaways are taken verbatim from the approved design mockup.
my $TK_BINO = '<path d="M7 4.5h2.5l1 3.5M17 4.5h-2.5l-1 3.5"/><circle cx="6.5" cy="14" r="3.6"/><circle cx="17.5" cy="14" r="3.6"/><path d="M10 13.5h4"/>';
my $TK_SCALE= '<path d="M12 4v16M7.5 20h9M5 8h14"/><path d="M5 8l-2.3 5.4a2.6 2.6 0 005.2 0zM19 8l-2.3 5.4a2.6 2.6 0 005.2 0z"/>';
my $TK_BARS = '<path d="M5.5 19V11M12 19V5.5M18.5 19v-5.5"/>';
my $TK_NODE = '<circle cx="6" cy="6.5" r="2"/><circle cx="18" cy="8.5" r="2"/><circle cx="10.5" cy="17.5" r="2"/><path d="M7.7 7.7l1.5 8M8 6.9l8 1.2M16.6 10.1l-4.6 6"/>';
my @TK_ICONS = ($TK_BINO,$TK_SCALE,$TK_BARS,$TK_NODE);
my %TAKEAWAYS = (
  'macro-08-streaming-native-limits' => [
    ['Streaming-native single-buyer experiments failed to scale','Apple and DAZN could not make standalone single-buyer models viable. Hybrid and tiered structures prevailed.'],
    ['Tier-1 auctions chose hybrid, not streaming-native exclusive','Premier League, Serie A and Champions League retained traditional operators and layered in streamers.'],
    ['Two structural pressures define the market','Unit economics and distribution depth & piracy resistance prevent a single platform from owning it all.'],
    ['Three configurations are now competing','Traditional pay-TV, hybrid streamer partnerships, and multi-rights platform plays — each with advantages and constraints.'],
  ],
  'macro-01-trophy-to-operating' => [
    ['The trophy era of ownership is closing','Two decades of football capital bought soft power and brand. The next decade is deployed for measurable return.'],
    ['Apollo–Atlético marks the arrival of the LBO','It is the first big-five control deal underwritten as a classic leveraged buyout by a generalist alternatives manager.'],
    ['PIF is reclassifying sport, not exiting it','Its 2026 reset moves assets toward privatisation and operating discipline, shifting clubs onto commercial governance and reporting burdens.'],
    ['The binding constraint is leadership, not capital','The scarce resource is executives who can hold financial discipline and football culture at once — not money or governance.'],
  ],
  'macro-02-mco-consolidation' => [
    ['Multi-club ownership has become the default','Just under forty-eight per cent of Big Five clubs now sit inside groups. The acquisition phase is settled.'],
    ['Only two groups have built real integration','City Football Group and Red Bull show audited cross-club synergies; the rest remain portfolios of clubs sharing an owner.'],
    ['The regulator has hardened against the model','UEFA Article 5 tightened in 2025 — blind trusts and strict assessment dates raise the operating cost for every group.'],
    ['Value comes from platforms, not assembly','The open question is whether assembled groups commit to integration capability — and whether the regulator lets them try.'],
  ],
  'macro-03-usa-mega-cycle' => [
    ['The asset class caught up to the audience','US soccer\'s audience grew for two decades; what changed is that private capital now treats it as a primary deployment category.'],
    ['The World Cup upside is already priced in','Valuations re-rated and broadcast deals were signed before the tournament — the post-2026 window rewards operators, not asset buyers.'],
    ['Two Division One models will compete','USL Premier\'s 2028 open-pyramid launch pressure-tests MLS\'s closed-franchise system; the winner sets the decade\'s operating baseline.'],
    ['The open question is a third capital pole','Whether the money entering US soccer builds a rival to Europe and the Gulf, or funds a still-secondary market.'],
  ],
  'l3-barcelona-crisis-recovery' => [
    ['A structural crisis, not an accident','Wages compounded faster than revenue through the 2010s; COVID pushed the wage-to-revenue ratio above 100 per cent and debt near €1.35bn.'],
    ['The Laporta levers registered the squad','Forward-selling broadcast rights, divesting Barça Studios, and structuring stadium debt cleared registration headroom by monetising future revenue.'],
    ['The recovery is genuine but partial','By 2026 the sporting-cost ratio and debt have improved markedly, yet each lever pulled is a future revenue line the club no longer keeps.'],
    ['The heritage tier now has a playbook','Member-owned clubs cannot summon sovereign cheques; rights monetisations and securitised debt let them absorb capital without ceding control.'],
  ],
  'l4-pif-phase-2' => [
    ['Absence from the six ecosystems is not exit','Sport left PIF\'s named priority ecosystems, but the assets remain inside the portfolio, most likely within the Strategic Portfolio.'],
    ['Al-Hilal is privatisation with retained influence','PIF divested seventy per cent to Kingdom Holding while keeping combined economic exposure near seventeen per cent and imposing listed-company discipline.'],
    ['The Big Four are redistributed, not liquidated','Direct exposure falls and operating mandates sharpen as clubs move to commercially-minded or sector-aligned hosts; the architecture survives in disciplined form.'],
    ['The redeployment reads as sophistication, not retreat','Capital is leaving sport near-term under war-period pressure, but the preserved 2034 pipeline suggests a re-architected, not emptied, structure.'],
  ],
  'l6-apple-mls-case-study' => [
    ['The standalone paywall was the wrong bet','MLS Season Pass at $99 never reached the subscriber depth the revenue-share upside required; premium pricing demands premium content scale.'],
    ['The restructure traded depth for reach','From 2026 MLS sits inside the Apple TV bundle at no incremental cost, shifting the deal\'s commercial geometry from subscriber depth to reach.'],
    ['A smaller headline masks strategic logic','Facing Apple\'s 2027 opt-out, MLS preserved cash against the downside, removed paywall friction, and aligned the deal with its mass-market scale.'],
    ['The 2029 renewal turns on optionality','The side with more options — a multi-broadcaster contest or an Apple content extension — will set the next cycle\'s price.'],
  ],
  'l6-bein-mena-fragmentation' => [
    ['The structural-decline narrative outran its evidence','beIN\'s premium portfolio expanded, not contracted — Premier League, La Liga, UEFA and Formula One all renewed at or above prior-cycle terms.'],
    ['The Saudi challenger dissolved against itself','SSC launched, lost the Saudi Pro League to Thmanyah, and closed within four years — turnover orthogonal to beIN\'s Western-rights position.'],
    ['The genuine pressures are real but narrow','Portfolio gaps in Serie A and Bundesliga, plus MENA\'s young streaming-first audience, name honest weaknesses without proving retreat.'],
    ['DAZN is the threat that matters, not SSC','A PIF-backed streaming-native operator is the serious forward risk, but its MENA expansion is unrealised and Ligue 1 deal collapsed.'],
  ],
  'l8-data-led-underdogs' => [
    ['A shared data stack, not a shared budget','Hearts, Union SG, Como, Ipswich and Bodø/Glimt overperform their wage bills; five buy Jamestown Analytics, the sixth builds the model in-house.'],
    ['The value compounds across three functions','Beyond targeted recruitment, the same data plumbing drives opposition analysis and, increasingly, head-coach search calibrated to each club.'],
    ['The stack is the cheapest senior hire','Costing less than one mid-tier transfer, its edge concentrates in the under-25 market before global scouting consensus catches up.'],
    ['The substrate is the first moat, not the last','Once universal, data access becomes table stakes; the durable edge shifts to coaching identity, academy pipeline, and executive bench.'],
  ],
);

my $ICO_CLOCK = '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>';
my $ICO_CAL   = '<rect x="4" y="5" width="16" height="16" rx="1.5"/><path d="M4 9h16M8 3v4M16 3v4"/>';
my $ICO_TAG   = '<path d="M20 12l-8 8-9-9V3h8z"/><circle cx="7.5" cy="7.5" r="1.4"/>';

sub art_breadcrumb {
  my ($a,$raw)=@_;
  if ($raw && $raw =~ /<div class="article-eyebrow">(.*?)<\/div>/s) {
    my $e=$1; $e =~ s/<[^>]+>/ · /g; $e =~ s/\s*·\s*(·\s*)+/ · /g; $e =~ s/\s+/ /g; $e =~ s/^[\s·]+|[\s·]+$//g;
    my @p = split / · /, uc($e);
    my $first = shift @p;
    return '<b>'.esc($first).'</b>'.(@p?' · '.esc(join(' · ',@p)):'');
  }
  my @p = (uc($a->{type}));
  push @p, 'L'.$a->{layer} if $a->{layer} ne '';
  push @p, uc($a->{theme}) if $a->{theme} ne '';
  my $first = shift @p;
  return '<b>'.esc($first).'</b>'.(@p?' · '.esc(join(' · ',@p)):'');
}

# Supplementary images inserted within an article body (slug => image path)
my %INLINE = (
  'macro-02-mco-consolidation'   => 'assets/img/articles/macro-02-inline.jpg',
);
sub build_article {
  my ($a)=@_;
  my $slug=$a->{slug};
  my $src="redesign/src-posts/$slug.html";
  my ($raw,$title_html,$standfirst,$prose,$signals);
  my $is_live = (-e $src);
  if ($is_live) {
    $raw = slurp($src);
    $title_html = ($raw =~ /<h1 class="article-title">(.*?)<\/h1>/s) ? $1 : esc($a->{title});
    $standfirst = ($raw =~ /<p class="article-deck">(.*?)<\/p>/s) ? $1 : esc($a->{dek});
    # Prose = article-body up to the Signals aside (whether it's a sibling after
    # the body's </div> or nested inside it) or the article close. Strip a trailing
    # body-closing </div> when present (sibling case).
    if ($raw =~ /<div class="article-body">(.*?)(?:<aside class="signals"|<\/article>)/s) { $prose=$1; $prose =~ s/\s*<\/div>\s*$//; }
    else { $prose=''; }
    $signals = ($raw =~ /<aside class="signals">(.*?)<\/aside>/s) ? $1 : '';
  } else {
    $title_html = esc($a->{title});
    $standfirst = esc($a->{dek});
    $prose = '';
  }

  # sections + numbering
  my @secs = ($prose =~ /<h2>(.*?)<\/h2>/gs);
  my $n=0;
  $prose =~ s{<h2>(.*?)</h2>}{ $n++; '<h2 id="sec'.$n.'" class="prose-h2"><span class="prose-h2-num">'.sprintf('%02d',$n).'</span> '.$1.'</h2>' }ge;
  # optional supplementary image inserted mid-article (before section 03, else appended)
  if (my $inl = $INLINE{$slug}) {
    my $fig = '<figure class="prose-fig"><img src="/'.$inl.'" alt="" loading="lazy"></figure>';
    if ($prose =~ /<h2 id="sec3"/) { $prose =~ s/(<h2 id="sec3")/$fig\n$1/; } else { $prose .= "\n".$fig; }
  }
  # anchor the footnotes for the TOC "sources" entry
  my $has_notes = ($prose =~ /<aside class="footnotes"/);
  $prose =~ s/<aside class="footnotes"/<aside id="sources" class="footnotes"/;

  # TOC
  my @toc;
  my $i=0;
  for my $s (@secs){ $i++; push @toc, ['sec'.$i, sprintf('%02d',$i), $s]; }
  push @toc, ['sources', sprintf('%02d',++$i), 'Appendix &amp; sources'] if $has_notes;
  my $toc_html = join("\n          ", map {
    '<li><a class="toc-link" href="#'.$_->[0].'"><span class="toc-num">'.$_->[1].'</span><span>'.$_->[2].'</span></a></li>'
  } @toc);

  # meta strip
  my $mread = $a->{read} ne '' ? $a->{read}.' min' : '—';
  my $mpub  = $a->{date} ne '' ? fmtdate($a->{date}) : 'In production';
  my $mtag  = uc($a->{type}).($a->{theme} ne '' ? ' · '.uc($a->{theme}) : '');
  my $metastrip =
    '<div class="art-meta-cell"><svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.4">'.$ICO_CLOCK.'</svg><span><span class="amc-k">Read</span><br><span class="amc-v">'.$mread.'</span></span></div>'.
    '<div class="art-meta-cell"><svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.4">'.$ICO_CAL.'</svg><span><span class="amc-k">Published</span><br><span class="amc-v">'.$mpub.'</span></span></div>'.
    '<div class="art-meta-cell"><svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.4">'.$ICO_TAG.'</svg><span><span class="amc-k">Filed under</span><br><span class="amc-v">'.esc($mtag).'</span></span></div>';

  # hero
  my $hp = (-e "assets/img/articles/$slug-hero.jpg") ? "assets/img/articles/$slug-hero.jpg" : "assets/img/articles/$slug.jpg";
  my %HERO_FULL = ('l9-stadium-365-day-venue'=>1, 'profile-david-beckham'=>1, 'l4-fsg-liverpool'=>1);   # composite/montage/illustration heroes shown uncropped (natural aspect)
  my $hcls = $HERO_FULL{$slug} ? ' art-hero--full' : '';
  my $hero = (-e $hp) ? '<div class="art-hero'.$hcls.'"><img src="/'.$hp.'?v='.fver($hp).'" alt="" ></div>' : '';

  # Optional author byline (rendered only when the article names an author).
  my $byline = '';
  if (($a->{author}//'') ne '') {
    my $aimg = $a->{author_img} // '';
    my $av = ($aimg && -e $aimg)
      ? '<img src="/'.$aimg.'?v='.fver($aimg).'" alt="'.esc($a->{author}).'" width="32" height="32" style="width:32px;height:32px;border-radius:50%;object-fit:cover;border:1px solid var(--line);flex-shrink:0;display:block;">'
      : '';
    my $nm = ($a->{author_url}//'') ne ''
      ? '<a href="'.esc($a->{author_url}).'" target="_blank" rel="noopener" style="color:var(--ink);font-weight:600;text-decoration:none;">'.esc($a->{author}).'</a>'
      : '<span style="color:var(--ink);font-weight:600;">'.esc($a->{author}).'</span>';
    $byline = '<div class="art-byline" style="display:flex;align-items:center;gap:11px;margin:0 0 34px;">'.$av.
              '<span style="font-family:var(--sans);font-size:14px;color:var(--ink-3);">Written by '.$nm.'</span></div>'."\n      ";
  }

  # body content
  my $body_main;
  if ($is_live) {
    $body_main = '<div class="article-prose">'."\n".$prose."\n".'</div>';
    $body_main .= "\n".'<aside class="art-signals">'.$signals.'</aside>' if $signals && $signals =~ /\S/;
  } else {
    $body_main = '<div class="art-prodnote"><span class="apn-tag">In production</span><h3>This analysis is in production</h3><p>The Ledger is actively researching this piece. The summary above outlines the thesis; the full analysis, data, and sources will publish here.</p></div>';
  }

  # related sidebar — 3 other live pieces
  my @rel = grep { $_->{slug} ne $slug } @live;
  @rel = @rel[0..2] if @rel>3;
  my $rel_html = join("\n          ", map {
    my $r=$_; my ($t)=ov_parts($r);
    '<a class="art-rel-item" href="'.esc($r->{url}).'">'.art_thumb($r,'art-rel-thumb').
    '<div><div class="art-rel-cat">'.esc($t).'</div><div class="art-rel-title">'.esc($r->{title}).'</div><div class="art-rel-date">'.(fmtdate($r->{date})||'In production').'</div></div></a>'
  } @rel);

  my $bc = art_breadcrumb($a,$raw);

  my $body = <<"HTML";
<div class="art-wrap">
  <div class="art-grid">
    <aside class="art-side">
      <a class="art-back" href="/ledger"><span class="arw" style="transform:rotate(180deg);display:inline-block">→</span> Back to The Ledger</a>
      <div class="art-block art-block--toc">
        <div class="art-side-label">Overview</div>
        <ul class="toc-list">
          $toc_html
        </ul>
      </div>
      <div class="art-block">
        <div class="art-side-label">Article info</div>
        <div class="art-info-row"><svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5">$ICO_CLOCK</svg><b>$mread</b> read</div>
        <div class="art-info-row"><svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5">$ICO_CAL</svg>Published <b>$mpub</b></div>
        <div class="art-info-row"><svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5">$ICO_TAG</svg>@{[esc($mtag)]}</div>
        <button class="art-save art-info-row" type="button" aria-pressed="false"><svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5"><path d="M6 4h12v16l-6-4-6 4z"/></svg>Save article</button>
      </div>
      <div class="art-block">
        <div class="art-side-label">Related articles</div>
        $rel_html
      </div>
      <div class="fr-news">
        <h4>Stay ahead of the game.</h4>
        <p>Join thousands of leaders shaping the business of football.</p>
        <form onsubmit="return false"><input type="email" placeholder="Your email" aria-label="Your email"><button type="submit">Subscribe to newsletter</button></form>
      </div>
    </aside>

    <article class="art-main">
      <div class="art-breadcrumb">$bc</div>
      <h1 class="art-title">$title_html</h1>
      <p class="art-standfirst">$standfirst</p>
      $byline$hero
      <div class="art-metastrip">$metastrip</div>
      $body_main
    </article>
  </div>
</div>
<script>
(function(){
  var links=[].slice.call(document.querySelectorAll('.toc-link'));
  var save=document.querySelector('.art-save');
  if(save) save.addEventListener('click',function(){this.classList.toggle('on');this.setAttribute('aria-pressed',this.classList.contains('on')?'true':'false');});
  var secs=links.map(function(l){return document.getElementById(l.getAttribute('href').slice(1));}).filter(Boolean);
  if(!secs.length) return;
  var obs=new IntersectionObserver(function(es){
    es.forEach(function(e){ if(e.isIntersecting){ var id=e.target.id;
      links.forEach(function(l){ l.classList.toggle('active', l.getAttribute('href')==='#'+id); }); } });
  },{rootMargin:'-90px 0px -70% 0px',threshold:0});
  secs.forEach(function(s){obs.observe(s);});
})();
</script>
HTML

  render_page(out=>"posts/$slug.html", active=>"ledger",
    title=>$a->{title}." — The Football Ledger",
    desc=>$a->{dek}//$a->{title},
    canonical=>"/posts/$slug", body=>$body);
}

build_article($_) for grep { !$_->{standalone} } @arts;   # standalone posts ship as self-contained HTML in /posts (not wrapped by the article template)
build_article($_) for @PEOPLE;   # in-production stub pages for the people profiles

# ============================================================
#  ENTITIES — directory
# ============================================================
my @DIRLAYERS = (
  {id=>1, name=>'Governance', tag=>'Governance', desc=>'The rules, regulators, and institutions that govern the game.'},
  {id=>2, name=>'Leagues &amp; Competitions', tag=>'Leagues', desc=>'The leagues and competitions where the game is played.'},
  {id=>3, name=>'Clubs &amp; Multi-Club Ownership', tag=>'Clubs/MCO', desc=>'Clubs at the heart of the system and the ownership groups behind them.'},
  {id=>4, name=>'Capital', tag=>'Capital', desc=>'Investors and capital providers fuelling growth across football.'},
  {id=>5, name=>'Agencies', tag=>'Agencies', desc=>'Agents and agencies representing players, managers, and clubs.'},
  {id=>6, name=>'Media &amp; Broadcasting', tag=>'Media', desc=>'Broadcasters and streaming platforms distributing football worldwide.'},
  {id=>7, name=>'Commercial', tag=>'Commercial', desc=>'Brands and platforms powering commercial revenue and fan engagement.'},
  {id=>8, name=>'Football-Tech', tag=>'Football-Tech', desc=>'Technology and data companies driving performance and operations.'},
  {id=>9, name=>'Stadium / Fan Experience', tag=>'Stadium/Fan', desc=>'Venues, operators, and platforms shaping the matchday experience.'},
);
my %TYPLABEL = (MCO=>'Multi-club ownership', PE=>'Private equity', agency=>'Agencies', broadcaster=>'Broadcasters', commercial=>'Commercial', confederation=>'Confederations', credit=>'Credit funds', 'fan-platform'=>'Fan platforms', federation=>'Federations', 'football-tech'=>'Football-tech', league=>'Leagues', regulator=>'Regulators', sovereign=>'Sovereign funds', stadium=>'Stadiums', structured=>'Structured capital');
my %POP = (broadcaster=>'broadcasters', PE=>'pe', stadium=>'stadiums', 'football-tech'=>'technology', agency=>'agencies', regulator=>'regulators', federation=>'federations');
my %featRank; for my $L (@LAYERS){ next if $L->{only}; my $r=0; $featRank{$_}=$r++ for @{$L->{feat}}; }

sub ent_card_dir {
  my ($e,$tag)=@_; my $s=$e->{slug}; my $p=logo_path($s);
  my $logo = ($p) ? '<img src="/'.$p.'" alt="'.esc($e->{name}).'" loading="lazy">'
                     : '<span class="ent-card-mono">'.mono($e->{name}).'</span>';
  my @pop; push @pop, $POP{$e->{type}} if $POP{$e->{type}}; push @pop, 'clubs' if $e->{layer} eq '3';
  return
  '<a class="ent-card" href="/entities/'.$s.'.html" data-name="'.esc(lc $e->{name}).'" data-desc="'.esc(lc($e->{summary}//'')).'" data-layer="'.$e->{layer}.'" data-type="'.esc($e->{type}//'').'" data-pop="'.join(' ',@pop).'">'."\n".
  '          <div class="ent-card-logo">'.$logo.'</div>'."\n".
  '          <div class="ent-card-name">'.esc($e->{name}).'</div>'."\n".
  '          <div class="ent-card-desc">'.esc(trunc($e->{summary},96)).'</div>'."\n".
  '          <span class="ent-card-tag">L'.$e->{layer}.' · '.$tag.'</span>'."\n".
  '        </a>';
}

my $dir_sections = '';
# Layer 07 Commercial is grouped into commercial sub-categories (as on the legacy map)
my %ebs; $ebs{$_->{slug}}=$_ for @ents;
my @L7GROUPS = (
  ['Kit Suppliers',        [qw(nike adidas puma new-balance)]],
  ['Shirt Sponsors',       [qw(emirates etihad qatar-airways riyadh-air-alula-neom)]],
  ['Merchandise & Licensing',[qw(fanatics ea-sports)]],
  ['Marketing & Data',     [qw(two-circles)]],
);
for my $L (@DIRLAYERS) {
  my @in = grep { $_->{layer} eq $L->{id} } @ents;
  @in = sort { ($featRank{$a->{slug}}//999) <=> ($featRank{$b->{slug}}//999) || lc($a->{name}) cmp lc($b->{name}) } @in;
  next unless @in;
  my $cnt = scalar @in;
  my ($grouped, $body, $viewall) = (0, '', '<span></span>');
  if ($L->{id} eq '7') {
    $grouped = 1;
    my %used;
    for my $g (@L7GROUPS) {
      my @gc = grep { defined } map { $ebs{$_} } @{$g->[1]};
      next unless @gc; $used{$_->{slug}}=1 for @gc;
      $body .= '<div class="dir-subgroup"><div class="dir-subhead">'.$g->[0].'</div><div class="dir-cards">'."\n        ".
               join("\n        ", map { ent_card_dir($_,$L->{tag}) } @gc)."\n      </div></div>\n      ";
    }
    my @rest = grep { !$used{$_->{slug}} } @in;
    if (@rest) {
      $body .= '<div class="dir-subgroup"><div class="dir-subhead">Other commercial</div><div class="dir-cards">'."\n        ".
               join("\n        ", map { ent_card_dir($_,$L->{tag}) } @rest)."\n      </div></div>";
    }
  } else {
    $body = '<div class="dir-cards">'."\n        ".join("\n        ", map { ent_card_dir($_,$L->{tag}) } @in)."\n      </div>";
    $viewall = ($cnt>5) ? '<button class="dir-viewall" type="button"><span class="dvl-txt">View all '.$cnt.'</span> <span class="arw">→</span></button>' : '<span></span>';
  }
  $dir_sections .=
  '<section class="dir-layer'.($grouped?' dir-layer--grouped':'').'" data-layer="'.$L->{id}.'" data-count="'.$cnt.'">'."\n".
  '      <div class="dir-layer-head">'."\n".
  '        <span class="dir-layer-ico"><svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.3">'.$LICO{$L->{id}}.'</svg></span>'."\n".
  '        <div><div class="dir-layer-h"><span class="dir-layer-num">'.sprintf('%02d',$L->{id}).'</span><span class="dir-layer-name">'.$L->{name}.'</span></div><div class="dir-layer-desc">'.$L->{desc}.'</div></div>'."\n".
  '        '.$viewall."\n".
  '      </div>'."\n".
  '      '.$body."\n".
  '    </section>'."\n    ";
}

# rail layer buttons + type options
my $dir_rail = join("\n          ", map {
  my $L=$_;
  '<button class="fr-layer" type="button" data-layer="'.$L->{id}.'" aria-pressed="false"><span class="fr-layer-ico"><svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.4">'.$LICO{$L->{id}}.'</svg></span><span class="fr-layer-num">'.sprintf('%02d',$L->{id}).'</span> '.$L->{tag}.'</button>'
} @DIRLAYERS);
my %tyPresent; $tyPresent{$_->{type}}++ for @ents;
my $dir_types = join("\n          ", map {
  '<option value="'.esc($_).'">'.esc($TYPLABEL{$_}//$_).'</option>'
} sort { ($TYPLABEL{$a}//$a) cmp ($TYPLABEL{$b}//$b) } grep { $_ ne '' } keys %tyPresent);

# ---------- entity detail (reskin legacy profiles) ----------
my $EI_SHIRT = '<path d="M8 4l-4 2 1.2 4 1.8-.5V20h10V9.5l1.8.5L20 6l-4-2a2.6 2.6 0 01-2 1 2.6 2.6 0 01-2-1z"/>';
my $EI_PIN   = '<path d="M12 21s7-5.6 7-11a7 7 0 10-14 0c0 5.4 7 11 7 11z"/><circle cx="12" cy="10" r="2.5"/>';
my $EI_USER  = '<circle cx="12" cy="8" r="4"/><path d="M4.5 20c0-3.6 3.4-6 7.5-6s7.5 2.4 7.5 6"/>';
my $EI_BARS  = '<path d="M5 20V11M12 20V5M19 20v-6"/><path d="M3 20h18"/>';
sub fact_icon {
  my ($lab)=@_; local $_=lc $lab;
  return ($ICO_CAL) if /found/;
  return ($EI_PIN)  if /headquart|based|location/;
  return ($EI_USER) if /leader|ceo|chair/;
  return ($EI_BARS) if /scale|revenue|aum|assets|value/;
  return ($EI_SHIRT) if /type|categ/;
  return $ICO_TAG;
}
sub esc_attr { my ($s)=@_; $s=esc($s); $s =~ s/"/&quot;/g; return $s; }

sub build_entity {
  my ($e)=@_; my $slug=$e->{slug};
  my $src="redesign/src-entities/$slug.html";
  return unless -e $src;
  my $raw=slurp($src);

  my $eyebrow = ($raw =~ /<div class="eyebrow">(.*?)<\/div>\s*<h1/s) ? $1 : '';
  $eyebrow =~ s/<[^>]+>/ /g; $eyebrow =~ s/\s*·\s*/ · /g; $eyebrow =~ s/\s+/ /g; $eyebrow =~ s/^[\s·]+|[\s·]+$//g;
  my @ep = split / · /, $eyebrow;
  my $ov_first = @ep ? shift @ep : uc($e->{type}//'');
  my $overline = '<b>'.esc(uc $ov_first).'</b>'.(@ep?' · '.esc(uc join(' · ',@ep)):'');

  my $name = ($raw =~ /<h1 class="entity-title">(.*?)<\/h1>/s) ? $1 : esc($e->{name});
  my $deck = ($raw =~ /<p class="entity-deck">(.*?)<\/p>/s) ? $1 : esc($e->{summary}//'');

  # facts -> meta strip (first 5)
  my @facts;
  while ($raw =~ /<div class="fact"><div class="fact-label">(.*?)<\/div><div class="fact-value">(.*?)<\/div><\/div>/gs) {
    push @facts, [$1,$2];
  }
  @facts = @facts[0..4] if @facts>5;
  my $metastrip = join('', map {
    my ($k,$v)=@$_;
    '<div class="art-meta-cell"><svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.4">'.fact_icon($k).'</svg><span><span class="amc-k">'.esc($k).'</span><br><span class="amc-v">'.$v.'</span></span></div>'
  } @facts);

  # sections
  my @sec;   # [label, contentHtml]
  while ($raw =~ /<section class="section">(.*?)<\/section>/gs) {
    my $inner=$1;
    my $label = ($inner =~ /<div class="section-label">(.*?)<\/div>/s) ? $1 : '';
    (my $content = $inner) =~ s/<div class="section-label">.*?<\/div>//s;
    $content =~ s/<h2>(.*?)<\/h2>/<h3>$1<\/h3>/s;   # editorial headline -> serif subhead
    $content =~ s/^\s+//; $content =~ s/\s+$//;
    push @sec, [$label, $content];
  }

  my $n=0;
  my $prose = join("\n", map {
    my ($lab,$content)=@$_; $n++;
    '<div class="ent-h2" id="esec'.$n.'"><span class="ent-h2-num">'.sprintf('%02d',$n).'</span> '.esc(uc $lab).'</div>'."\n".$content
  } @sec);
  my $ti=0;
  my $toc = join("\n          ", map {
    my ($lab)=@$_; $ti++;
    '<li><a class="toc-link" href="#esec'.$ti.'"><span class="toc-num">'.sprintf('%02d',$ti).'</span><span>'.esc($lab).'</span></a></li>'
  } @sec);

  # logo
  my $lp=logo_path($slug);
  my $logo = ($lp) ? '<img src="/'.$lp.'" alt="'.esc_attr($e->{name}).'">'
                      : '<span class="ent-logo-mono">'.mono($e->{name}).'</span>';

  # breadcrumb
  my ($dl) = grep { $_->{id} eq $e->{layer} } @DIRLAYERS;
  my $lname = $dl ? $dl->{tag} : 'Layer '.$e->{layer};
  my $crumbs = '<a href="/entities">Ecosystem</a><span class="sep">/</span><a href="/entities#layer-'.$e->{layer}.'">Layer '.sprintf('%02d',$e->{layer}).' · '.$lname.'</a><span class="sep">/</span><span>'.esc($e->{name}).'</span>';

  my $body = <<"HTML";
<div class="art-wrap">
  <nav class="ent-crumbs" aria-label="Breadcrumb">$crumbs</nav>
  <header class="ent-header">
    <div class="ent-logo-big">$logo</div>
    <div>
      <div class="ent-overline">$overline</div>
      <h1 class="ent-name">$name</h1>
      <p class="ent-deck">$deck</p>
    </div>
  </header>
  <div class="art-metastrip art-metastrip--5">$metastrip</div>

  <div class="art-grid">
    <aside class="art-side">
      <a class="art-back" href="/entities"><span class="arw" style="transform:rotate(180deg);display:inline-block">→</span> Back to Ecosystem</a>
      <div class="art-block art-block--toc">
        <div class="art-side-label">On this profile</div>
        <ul class="toc-list">
          $toc
        </ul>
      </div>
      <div class="fr-news">
        <h4>Stay ahead of the game.</h4>
        <p>Join thousands of leaders shaping the business of football.</p>
        <form onsubmit="return false"><input type="email" placeholder="Your email" aria-label="Your email"><button type="submit">Subscribe to newsletter</button></form>
      </div>
    </aside>
    <article class="art-main">
      <div class="article-prose">
$prose
      </div>
    </article>
  </div>
</div>
<section class="wrap section" style="padding-top:0">
  <div class="cta-onesystem">
    <div class="cta-onesystem-left">
      <span class="cta-onesystem-ico"><svg width="72" height="72" viewBox="0 0 80 80" fill="none" stroke="currentColor" stroke-width="1.1"><circle cx="40" cy="40" r="30"/><circle cx="40" cy="40" r="6"/><circle cx="40" cy="12" r="3"/><circle cx="64" cy="30" r="3"/><circle cx="58" cy="62" r="3"/><circle cx="20" cy="60" r="3"/><circle cx="14" cy="28" r="3"/><path d="M40 18v16M46 40l15-8M44 44l12 16M36 44l-14 14M34 40l-14-10"/></svg></span>
      <div>
        <h3>One system. Infinite connections.</h3>
        <p>Explore how @{[esc($e->{name})]} fits into the football business ecosystem — and how value flows between every layer.</p>
      </div>
    </div>
    <a class="btn btn--primary" href="/entities">Explore the ecosystem <span class="arw">→</span></a>
  </div>
</section>
<script>
(function(){
  var links=[].slice.call(document.querySelectorAll('.toc-link'));
  var secs=links.map(function(l){return document.getElementById(l.getAttribute('href').slice(1));}).filter(Boolean);
  if(!secs.length) return;
  var obs=new IntersectionObserver(function(es){es.forEach(function(e){if(e.isIntersecting){var id=e.target.id;links.forEach(function(l){l.classList.toggle('active',l.getAttribute('href')==='#'+id);});}});},{rootMargin:'-90px 0px -70% 0px',threshold:0});
  secs.forEach(function(s){obs.observe(s);});
})();
</script>
HTML

  render_page(out=>"entities/$slug.html", active=>"entities",
    title=>$e->{name}." — The Football Ledger",
    desc=>$e->{summary}//$e->{name},
    canonical=>"/entities/$slug", body=>$body);
}
build_entity($_) for @ents;

my $ecount = scalar @ents;
my $dir = slurp("redesign/pages/entities.html");
$dir =~ s/\{\{ENTITY_COUNT\}\}/$ecount/g;
$dir =~ s/\{\{DIR_RAIL_LAYERS\}\}/          $dir_rail/;
$dir =~ s/\{\{DIR_TYPE_OPTIONS\}\}/          $dir_types/;
$dir =~ s/\{\{DIR_SECTIONS\}\}/    $dir_sections/;
render_page(out=>"entities/index.html", active=>"entities",
  title=>"Ecosystem — The Football Ledger",
  desc=>"A searchable directory of every actor in football's business — governing bodies, leagues, clubs, capital, agencies, media, commercial, football-tech and stadium operators.",
  canonical=>"/entities", body=>$dir);

# ---------- About ----------
render_page(out=>"about.html", active=>"about",
  title=>"About — The Football Ledger",
  desc=>"The Football Ledger is a neutral analytical publication on the business, governance, and capital of football — evidence-led deep-dives for readers who build, decide, and lead.",
  canonical=>"/about", body=>slurp("redesign/pages/about.html"));

# ---------- Join ----------
render_page(out=>"join.html", active=>"join",
  title=>"Join the Ledger — The Football Ledger",
  desc=>"Join The Football Ledger. We're looking for curious minds, clear thinkers, and structured writers — analysts, students, and industry insiders who understand football is a business.",
  canonical=>"/join", body=>slurp("redesign/pages/join.html"));

# ============================================================
#  THE EXCHANGE — football markets (index page)
#  Universe lives in content/exchange.json; tables are rendered
#  server-side for SEO. assets/exchange.js adds the live layer
#  (change %, sparklines, index cards) and swaps sample → live
#  once /api/quotes is wired. The site-wide ticker lives in the
#  header partial and is hydrated by assets/exchange-ticker.js.
# ============================================================
{
  my $X = JSON::PP->new->utf8->decode(slurp("content/exchange.json"));
  my %bylayer; push @{$bylayer{$_->{layer}}}, $_ for @{$X->{constituents}};

  # Real finance metrics (returns, volatility, dual beta, drawdown) keyed by slug.
  # Generated by scripts/build_metrics.ps1 -> metrics.json. Missing file / name
  # is handled gracefully (panel is simply omitted).
  my %metrics;
  if (-e "metrics.json") {
    my $M = eval { JSON::PP->new->utf8->decode(slurp("metrics.json")) };
    if ($M && $M->{metrics}) { $metrics{$_->{slug}} = $_ for @{$M->{metrics}}; }
  }

  # Live Ledger articles, newest first — the pool the detail-page "From the
  # Ledger" panel draws on (matched by name, then by layer as context).
  my @live_arts = sort { ($b->{date}||'') cmp ($a->{date}||'') }
                  grep { ($_->{status}//'') eq 'live' && $_->{url} && $_->{title} } @arts;

  my $cur_sym = sub { my($c)=@_; $c//=''; return $c eq 'USD'?'$':$c eq 'EUR'?"\xE2\x82\xAC":$c eq 'GBP'?"\xC2\xA3":$c eq 'TRY'?"\xE2\x82\xBA":$c eq 'AUD'?'A$':''; };
  my $fmtpx = sub { my($c,$n)=@_; my $v = sprintf(($n>=1?'%.2f':'%.3f'),$n); return $c eq 'GBX' ? $v.'p' : $cur_sym->($c).$v; };
  my $xlogo = sub {
    my($r)=@_;
    if ($r->{entitySlug}) { my $p=logo_path($r->{entitySlug}); return $p if $p; }
    for my $ext (qw(png svg jpg jpeg ico webp gif)) { my $p="assets/img/exchange/logos/$r->{slug}.$ext"; return $p if -e $p; }
    return '';
  };
  # Official domains, slug -> domain. Used only as a fallback when no local logo
  # exists: the crest is then hot-linked live from DuckDuckGo's icon service
  # (higher real-logo hit-rate than Google's favicon CDN, which returns blank
  # generic marks for many finance tickers). We never host the trademarked image
  # ourselves. Any slug missing here (or whose icon fails) shows its lettered
  # badge instead (via the onerror fallback below).
  my %logodomain = (
    'manchester-united'=>'manutd.com', 'juventus'=>'juventus.com', 'as-roma'=>'asroma.com',
    'lazio'=>'sslazio.it', 'borussia-dortmund'=>'bvb.de', 'ajax'=>'ajax.nl',
    'benfica'=>'slbenfica.pt', 'sporting-cp'=>'sporting.pt', 'fc-porto'=>'fcporto.pt',
    'celtic'=>'celticfc.com', 'fenerbahce'=>'fenerbahce.org',
    'besiktas'=>'bjk.com.tr', 'trabzonspor'=>'trabzonspor.org.tr', 'fc-kobenhavn'=>'fck.dk',
    'brondby'=>'brondby.com', 'silkeborg'=>'silkeborgif.com', 'aarhus-agf'=>'agf.dk',
    'aab-aalborg'=>'aabsport.dk',
    'comcast'=>'comcast.com', 'paramount'=>'paramount.com', 'fubotv'=>'fubo.tv',
    'walt-disney'=>'thewaltdisneycompany.com',
    'jd-sports'=>'jdsports.co.uk', 'under-armour'=>'underarmour.com', 'on-holding'=>'on.com',
    'flutter'=>'flutter.com', 'entain'=>'entaingroup.com', 'draftkings'=>'draftkings.com',
    'super-group'=>'betway.com', 'evoke'=>'888.com', 'electronic-arts'=>'ea.com',
    'spotify'=>'spotify.com', 'playtech'=>'playtech.com',
    'live-nation'=>'livenationentertainment.com', 'vivid-seats'=>'vividseats.com',
    # clubs / capital / media / commercial / tech without a local crest
    'galatasaray'=>'galatasaray.org', 'lazio'=>'sslazio.it',
    'netflix'=>'netflix.com', 'canal-plus'=>'canalplus.com', 'warner-bros-discovery'=>'wbd.com',
    'paramount'=>'paramount.com', 'fubotv'=>'fubo.tv',
    'adidas'=>'adidas.com', 'nike'=>'nike.com', 'puma'=>'puma.com',
    'cvc-capital-partners'=>'cvc.com', 'apollo-global'=>'apollo.com', 'ares-management'=>'aresmgmt.com',
    'genius-sports'=>'geniussports.com', 'sportradar'=>'sportradar.com', 'catapult'=>'catapultsports.com',
    # betting & gaming + ticketing newcomers
    'fdj-united'=>'groupefdj.com', 'lottomatica'=>'lottomaticagroup.com', 'betsson'=>'betssongroup.com',
    'kambi'=>'kambi.com', 'better-collective'=>'bettercollective.com', 'gambling-com'=>'gambling.com',
    'allwyn'=>'allwyn.com', 'catena-media'=>'catenamedia.com', 'raketech'=>'raketech.com',
    'codere-online'=>'codere.com', 'rush-street'=>'rushstreetinteractive.com',
    'basicnet'=>'basicnet.com', 'konami'=>'konami.com',
    'stubhub'=>'stubhub.com', 'cts-eventim'=>'eventim.de',
  );
  # Returns ($src, $is_local). $src is '' when nothing is available.
  my $logosrc = sub {
    my($r)=@_;
    my $p = $xlogo->($r);
    return ('/'.$p.'?v='.fver($p), 1) if $p;
    my $d = $logodomain{$r->{slug}//''};
    return ('https://icons.duckduckgo.com/ip3/'.$d.'.ico', 0) if $d;
    return ('', 0);
  };
  # Self-contained onerror: if a hot-linked crest fails to load, swap it for the
  # lettered badge in place (no dependency on exchange.js having run yet).
  my $onerr = q{ onerror="this.onerror=null;var s=document.createElement('span');s.className=this.getAttribute('data-mc');s.style.cssText=this.getAttribute('data-ms');s.textContent=this.getAttribute('data-m');this.parentNode.replaceChild(s,this)"};
  my $logo_img = sub { # ($r, css_class, size) -> <img> or mono <span>
    my($r,$cls,$sz)=@_;
    my($src,$loc)=$logosrc->($r);
    my $mono = esc($r->{mono}||mono($r->{name}));
    my $mcls  = $cls eq 'x-logo' ? 'x-mono' : $cls.' x-mono';
    my $mstyle = $cls eq 'x-logo' ? '' : 'width:'.$sz.'px;height:'.$sz.'px;flex:0 0 '.$sz.'px;font-size:18px';
    if ($src) {
      my $remote = $loc ? '' : ' referrerpolicy="no-referrer" loading="lazy" data-m="'.$mono.'" data-mc="'.$mcls.'" data-ms="'.esc_attr($mstyle).'"'.$onerr;
      return '<img class="'.$cls.'" src="'.$src.'" alt="" width="'.$sz.'" height="'.$sz.'"'.$remote.'>';
    }
    my $extra = $mstyle ? ' style="'.$mstyle.'"' : '';
    return '<span class="'.$mcls.'"'.$extra.'>'.$mono.'</span>';
  };
  my $badge = sub { my($r)=@_; return $logo_img->($r,'x-logo',30); };
  my $namecell = sub { my($r)=@_; my $nm=esc($r->{name});
    return '<a class="x-co-name" href="/exchange/'.esc_attr($r->{slug}).'">'.$nm.'</a>' if $r->{tradable};
    return $r->{entitySlug} ? '<a class="x-co-name" href="/entities/'.$r->{entitySlug}.'">'.$nm.'</a>'
                            : '<span class="x-co-name">'.$nm.'</span>'; };
  my $subnav = sub { my($act)=@_;
    my @t = (['Markets','/exchange'], ['Fan Tokens','/exchange/fan-tokens'], ['Compare','/exchange/compare']);
    return '<div class="x-subnav">'.join('', map { '<a href="'.$_->[1].'"'.($_->[0] eq $act ? ' class="on"' : '').'>'.esc($_->[0]).'</a>' } @t).'</div>'; };

  # Quick "today's move" pulse by group. The clubs cut now lives as a real tracked
  # index on the hero toggle, so it's dropped here to avoid two "FL Clubs" readings.
  my @cards = (
    { scope=>'all', label=>'All listed', idx=>'fl-index' },
    { scope=>'3',   label=>'Clubs', idx=>'fl-clubs-index' },
    { scope=>'7',   label=>'Commercial & Kit' },
    { scope=>'6',   label=>'Media & Broadcast' },
    { scope=>'8',   label=>'Football-tech' },
    { scope=>'9',   label=>'Stadium / Fan' },
  );
  my $cards_html = join('', map {
    '<div class="x-card" data-scope="'.$_->{scope}.'"'.($_->{idx} ? ' data-index="'.$_->{idx}.'"' : '').'><div class="x-card-label">'.esc($_->{label}).'</div><div class="x-card-val x-num">&mdash;</div><div class="x-card-chg"></div></div>'
  } @cards);

  # Betting & gaming is football's biggest shirt-sponsor category but isn't one of
  # the nine layers; it sits inside Commercial (L7) as a visible sub-group so the
  # cluster reads on its own without bending the taxonomy.
  my %betting = map { $_ => 1 } qw(flutter entain draftkings super-group evoke playtech
    fdj-united lottomatica betsson kambi better-collective gambling-com allwyn
    catena-media raketech codere-online rush-street);
  my $groups_html = '';
  for my $L (@{$X->{layers}}) {
    my $n = $L->{n};
    my @rows = @{ $bylayer{$n} || [] };
    my $head_html = '<div class="x-group"><div class="x-group-head"><span class="x-group-n">Layer '.$n.'</span><h2 class="x-group-title">'.esc($L->{name}).'</h2><span class="x-group-sub">'.(scalar @rows).' '.(@rows==1?'name':'names').'</span></div>';
    if (!@rows) { $groups_html .= $head_html.'<div class="x-note-row">'.esc($L->{note}||'').'</div></div>'; next; }
    # tradable first, then betting names last (so the sub-group sits together), then A–Z
    @rows = sort {
      (($b->{tradable}?1:0) <=> ($a->{tradable}?1:0))
      || (($betting{$a->{slug}}?1:0) <=> ($betting{$b->{slug}}?1:0))
      || (lc($a->{name}) cmp lc($b->{name}))
    } @rows;
    my $tbody = ''; my $betting_open = 0;
    for my $r (@rows) {
      if ($betting{$r->{slug}} && !$betting_open) {
        $tbody .= '<tr class="x-subhead"><td colspan="6"><span class="x-subhead-txt">Betting &amp; gaming</span><span class="x-subhead-note">Football&rsquo;s dominant shirt-sponsor category</span></td></tr>';
        $betting_open = 1;
      }
      if ($r->{tradable}) {
        my $sub = esc($r->{exchange}).' &middot; '.esc($r->{region});
        $tbody .= '<tr class="tradable" data-slug="'.esc_attr($r->{slug}).'" data-px="'.$r->{sample}.'" data-cur="'.esc_attr($r->{currency}).'" data-layer="'.$n.'">'
          .'<td class="l"><div class="x-co">'.$badge->($r).'<span>'.$namecell->($r).'<span class="x-co-sub">'.$sub.'</span></span></div></td>'
          .'<td class="l x-tkr">'.esc($r->{ticker}).'</td>'
          .'<td class="x-num x-px">'.$fmtpx->($r->{currency},$r->{sample}).'</td>'
          .'<td class="x-num x-chgabs hide-sm"></td>'
          .'<td><span class="x-chg"></span></td>'
          .'<td class="hide-sm x-spark-cell"></td></tr>';
      } else {
        $tbody .= '<tr class="private">'
          .'<td class="l"><div class="x-co">'.$badge->($r).'<span>'.$namecell->($r).'<span class="x-co-sub">'.esc($r->{note}||'').'</span></span></div></td>'
          .'<td class="l x-tkr">&mdash;</td>'
          .'<td class="x-priv" colspan="2"><span class="x-pill-priv">Private</span></td>'
          .'<td class="hide-sm"></td></tr>';
      }
    }
    $groups_html .= $head_html.'<table class="x-table"><thead><tr><th class="l">Company</th><th class="l">Ticker</th><th>Price</th><th class="hide-sm">Change</th><th>% Change</th><th class="hide-sm">7d</th></tr></thead><tbody>'.$tbody.'</tbody></table></div>';
  }

  my $n_listed = scalar(grep { $_->{tradable} } @{$X->{constituents}});
  my %exchset; $exchset{$_->{exchange}}=1 for grep { $_->{tradable} && $_->{exchange} } @{$X->{constituents}};
  my $n_exch = scalar(keys %exchset);
  my $n_clubs = scalar(grep { $_->{tradable} && ($_->{layer}//0)==3 } @{$X->{constituents}});

  my $xbody =
    '<section class="x-wrap x-hero">'
    .'<h1 class="h1">The <span class="serif-em">exchange.</span></h1>'
    .'<p class="deck hero-sub" style="margin-top:22px">The stock market of football &mdash; every publicly-traded company in the business of the game, grouped by the Ledger&rsquo;s nine layers.</p>'
    .'<div class="x-status"><span class="x-dot"></span> <span>Delayed end-of-day prices &middot; refreshed daily</span></div>'
    .'</section>'
    .'<section class="x-wrap">'.$subnav->('Markets').'</section>'
    .'<section class="x-wrap"><div class="x-index-hero" data-x-index-hero>'
    .'<div class="x-ih-side">'
    .'<div class="x-ih-toggle" role="tablist" aria-label="Index">'
    .'<button class="x-ih-tab active" data-index="fl-index" data-label="The Football Ledger Index" data-sub="Equal-weight &middot; all listed names">All listed</button>'
    .'<button class="x-ih-tab" data-index="fl-clubs-index" data-label="FL Clubs Index" data-sub="Equal-weight &middot; listed clubs only">Clubs</button>'
    .'</div>'
    .'<div class="x-ih-label">The Football Ledger Index</div><div class="x-ih-sub">Equal-weight &middot; all listed names</div>'
    .'<div class="x-ih-fig"><span class="x-ih-val x-num">&mdash;</span><span class="x-ih-chg x-num"></span></div>'
    .'<div class="x-ih-note">A football stock-market index, like the S&amp;P 500 &middot; a level (base 1,000), not a price</div>'
    .'<div class="x-ih-ranges x-ranges" role="tablist">'.join('', map { '<button class="x-range'.($_ eq '1Y'?' active':'').'" data-range="'.$_.'">'.$_.'</button>' } qw(1D 1W 1M 3M 6M YTD 1Y 5Y)).'</div></div>'
    .'<div class="x-ih-chart x-chart x-chart-sm" id="xIndexChart"><svg class="x-chart-svg" width="100%" height="100%" preserveAspectRatio="none"></svg><div class="x-cross-label"></div></div>'
    .'</div>'
    .'<details class="x-ih-method"><summary>How the index is built</summary>'
    .'<div class="x-ih-method-body"><p>The <strong>Football Ledger Index</strong> tracks all '.$n_listed.' publicly-listed football companies &mdash; across '.$n_exch.' exchanges &mdash; as a single market, so you can see how football&rsquo;s listed economy moves as a whole.</p>'
    .'<p>It is a <strong>market index, not a price</strong>. Like the S&amp;P 500 or the FTSE 100, the number is a level rather than dollars: it starts at <strong>1,000</strong> on its base date and moves with the group from there &mdash; a reading of 1,030 means the group is up 3% since the base, 950 means down 5%. Each company&rsquo;s own currency never enters it; only how far its shares have moved.</p>'
    .'<p>It is <strong>equal-weighted</strong>: every company counts the same, so the index reflects the whole group rather than being dominated by the largest names. The big figure is the current level; the percentage beside it is the move over the range you choose. Built from delayed end-of-day prices.</p>'
    .'<p>The <strong>FL Clubs Index</strong> (the &ldquo;Clubs&rdquo; toggle) is the same index, built the same way, but narrowed to the '.$n_clubs.' publicly-listed <strong>clubs</strong> only &mdash; no kit makers, broadcasters, betting houses or tech. It shares the same <strong>1,000</strong> base, so you can read the two side by side: how the clubs themselves have moved versus the whole business of football. One note &mdash; several listed clubs trade in their own currency (the Turkish clubs especially), and because the index follows each share in its own currency, local inflation can lift that line without the club being worth more in hard-currency terms.</p></div></details>'
    .'</section>'
    .'<section class="x-wrap" data-x-index>'
    .'<div class="x-cards-head">Today&rsquo;s move &middot; by segment</div>'
    .'<div class="x-cards">'.$cards_html.'</div>'
    .'<div class="x-movers" id="xMovers"></div>'
    .$groups_html
    .'<p class="x-foot-note">The Exchange tracks publicly-listed companies across football&rsquo;s nine layers, plus major private actors shown for reference. Prices are delayed and for information only &mdash; not investment advice. Private entities link to their Ledger profile.</p>'
    .'</section>'
    .'<script defer src="/assets/exchange.js?v='.$EXIXVER.'"></script>';

  utf8::encode($xbody);
  mkdir "exchange" unless -d "exchange";
  render_page(out=>"exchange/index.html", active=>"exchange",
    title=>"The Exchange — football stocks & markets — The Football Ledger",
    desc=>"Live-tracked share prices for every publicly-traded company in the business of football — clubs, capital, media, kit, football-tech and venues — grouped by the Ledger's nine layers.",
    canonical=>"/exchange", body=>$xbody);

  # ---- Per-stock detail pages: /exchange/<slug> ----
  my %layername = map { $_->{n} => $_->{name} } @{$X->{layers}};
  my $dbadge = sub { my($r)=@_; return $logo_img->($r,'x-d-logo',54); };
  # metric formatting for the key-metrics panel
  my $fmtpct  = sub { my($v)=@_; return '&mdash;' unless defined $v; return sprintf('%+.1f%%',$v); };
  my $pctcls  = sub { my($v)=@_; return '' unless defined $v; return $v>0?' up':($v<0?' down':''); };
  my $fmtbeta = sub { my($v)=@_; return '&mdash;' unless defined $v; return sprintf('%.2f',$v); };
  for my $r (@{$X->{constituents}}) {
    next unless $r->{tradable};
    my $mx = $metrics{$r->{slug}};
    my $metricPanel = '';
    if ($mx) {
      # Plain-English hover definitions (native title tooltips — work with no JS).
      my %mtip = (
        '1W'  => 'Price change over the past week',
        '1M'  => 'Price change over the past month',
        '3M'  => 'Price change over the past three months',
        '6M'  => 'Price change over the past six months',
        'YTD' => 'Change since 1 January this year',
        '1Y'  => 'Change versus twelve months ago',
      );
      my @perf = (
        ['1W',$mx->{ret1w}], ['1M',$mx->{ret1m}], ['3M',$mx->{ret3m}],
        ['6M',$mx->{ret6m}], ['YTD',$mx->{retYtd}], ['1Y',$mx->{ret1y}],
      );
      my $perfhtml = join('', map {
        '<div class="x-m" title="'.esc_attr($mtip{$_->[0]}||'').'"><div class="x-m-k">'.$_->[0].'</div><div class="x-m-v x-num'.$pctcls->($_->[1]).'">'.$fmtpct->($_->[1]).'</div></div>'
      } @perf);
      my $volv = defined $mx->{volatility}  ? sprintf('%.0f%%',$mx->{volatility})  : '&mdash;';
      my $ddv  = defined $mx->{maxDrawdown} ? sprintf('%.0f%%',$mx->{maxDrawdown}) : '&mdash;';
      my $offv = defined $mx->{offHigh}     ? sprintf('%.0f%%',$mx->{offHigh})     : '&mdash;';
      my $riskhtml =
        '<div class="x-m" title="How closely the stock tracks football&#39;s own listed market (~5y of weekly moves): 1.0 moves in line, above 1 swings more, below 1 is steadier."><div class="x-m-k">Beta &middot; Football Index</div><div class="x-m-v x-num">'.$fmtbeta->($mx->{betaIndex}).'</div></div>'
       .'<div class="x-m" title="The same sensitivity, measured against the broad stock market (S&amp;P 500) instead of football."><div class="x-m-k">Beta &middot; S&amp;P 500</div><div class="x-m-v x-num">'.$fmtbeta->($mx->{betaSp}).'</div></div>'
       .'<div class="x-m" title="How much the price swings, annualised. Higher means a bumpier ride; lower means steadier."><div class="x-m-k">Volatility (ann.)</div><div class="x-m-v x-num">'.$volv.'</div></div>'
       .'<div class="x-m" title="The worst peak-to-trough fall in the window: how far it dropped from a high before recovering. A measure of how scary it got."><div class="x-m-k">Max drawdown (5y)</div><div class="x-m-v x-num down">'.$ddv.'</div></div>'
       .'<div class="x-m" title="How far below its highest price of the past year it trades today."><div class="x-m-k">From 52-wk high</div><div class="x-m-v x-num'.((defined $mx->{offHigh} && $mx->{offHigh}<0)?' down':'').'">'.$offv.'</div></div>';
      $metricPanel =
        '<div class="x-metrics">'
       .'<div class="x-m-group"><div class="x-m-title">Performance</div><div class="x-m-grid x-m-grid-perf">'.$perfhtml.'</div></div>'
       .'<div class="x-m-group"><div class="x-m-title">Risk &amp; character</div><div class="x-m-grid">'.$riskhtml.'</div>'
       .'<div class="x-m-gloss">'
       .'<p class="x-m-note"><strong>Performance</strong> is the price change over each period &mdash; YTD is since 1 January, 1Y is versus twelve months ago.</p>'
       .'<p class="x-m-note"><strong>Beta</strong> measures how the stock moves against a benchmark (about five years of weekly returns): 1.0 moves in line, above 1 amplifies, below 1 is steadier. The <strong>Football Index</strong> beta is its sensitivity to football&rsquo;s own listed market; the <strong>S&amp;P 500</strong> beta to the broad market.</p>'
       .'<p class="x-m-note"><strong>Volatility</strong> is how much the price swings, annualised &mdash; higher means a bumpier ride. <strong>Max drawdown</strong> is the worst peak-to-trough fall in the window: how far the stock dropped from a high before recovering, a plain measure of how scary it got. <strong>From 52-week high</strong> is how far below its best price of the past year it trades today.</p>'
       .'<p class="x-m-tip">Tip: hover any figure above for a one-line definition.</p>'
       .'</div>'
       .'</div></div>';
    }
    my $lname = $layername{$r->{layer}} || '';
    my $meta = esc($r->{ticker}).' &middot; '.esc($r->{exchange}).' &middot; '.esc($r->{currency}).' &middot; '.esc($lname);
    my @st = (
      ['Previous close','x-st-prev'], ['52-week range','x-st-52'],
      ['Ticker',undef,esc($r->{ticker})], ['Exchange',undef,esc($r->{exchange})],
      ['Currency',undef,esc($r->{currency})], ['Layer',undef,'L'.$r->{layer}.' &middot; '.esc($lname)],
    );
    my $stats = join('', map {
      my $v = defined $_->[2] ? $_->[2] : '&mdash;';
      my $idc = defined $_->[1] ? ' '.$_->[1] : '';
      '<div class="x-stat"><div class="x-stat-k">'.$_->[0].'</div><div class="x-stat-v'.$idc.'">'.$v.'</div></div>'
    } @st);
    my $about = esc($r->{name}).' trades on '.esc($r->{exchange}).' under '.esc($r->{ticker}).'. It sits in the Ledger&rsquo;s '.esc($lname).' layer.';
    my $entity_btn = $r->{entitySlug} ? '<a class="x-btn" href="/entities/'.$r->{entitySlug}.'">Full Ledger profile &rarr;</a>' : '';

    # "From the Ledger" — related editorial, shown as CONTEXT only (never framed
    # as the cause of a price move). Match by name mention; fall back to pieces
    # from the same layer so the panel is useful even without a direct hit.
    my $ledgerPanel = '';
    {
      my $core = lc($r->{name});
      $core =~ s/\s*\([^)]*\)//g;                       # drop "(ESPN)" etc.
      $core =~ s/^(a\.?s\.?|s\.?s\.?|s\.?l\.?|a\.?f\.?c\.?|f\.?c\.?)\s+//; # club prefixes
      $core =~ s/^\s+|\s+$//g;
      my @hits;
      if (length($core) >= 3) {
        @hits = grep { index(lc($_->{title}),$core) >= 0 || index(lc($_->{dek}//''),$core) >= 0 } @live_arts;
      }
      my $note = 'Where this name turns up in our coverage &mdash; context, not a verdict on today&rsquo;s price.';
      if (!@hits) {
        @hits = grep { ($_->{layer}//'') eq ($r->{layer}//'') } @live_arts;
        $note = 'Related reading from the '.esc($lname).' layer &mdash; context, not a verdict on today&rsquo;s price.';
      }
      if (@hits) {
        @hits = @hits[0..2] if @hits > 3;
        my $items = join('', map {
          my $ar=$_;
          # @arts titles/types are raw UTF-8 bytes (regex-parsed from content.json);
          # decode to wide chars so the page-level utf8::encode doesn't double-encode.
          my $t = $ar->{title}; utf8::decode($t);
          my $ty = $ar->{type}||'Analysis'; utf8::decode($ty);
          '<a class="x-ledger-item" href="'.esc($ar->{url}).'">'
          .'<span class="x-l-cat">'.esc($ty).'</span>'
          .'<span class="x-l-title">'.esc($t).'</span>'
          .'<span class="x-l-date">'.(fmtdate($ar->{date})||'In production').'</span></a>'
        } @hits);
        $ledgerPanel =
          '<div class="x-ledger"><div class="x-m-title">From the Ledger</div>'
         .'<div class="x-ledger-list">'.$items.'</div>'
         .'<p class="x-ledger-note">'.$note.'</p></div>';
      }
    }

    my $db =
      '<section class="x-wrap" data-x-detail data-slug="'.esc_attr($r->{slug}).'" data-px="'.$r->{sample}.'" data-cur="'.esc_attr($r->{currency}).'" data-ticker="'.esc_attr($r->{ticker}).'" data-layer="'.$r->{layer}.'">'
      .'<a class="x-back" href="/exchange">&larr; The Exchange</a>'
      .'<div class="x-d-head">'.$dbadge->($r).'<div><h1 class="x-d-name">'.esc($r->{name}).'</h1><div class="x-d-meta">'.$meta.'</div></div></div>'
      .'<div class="x-d-quote"><span class="x-d-px x-num">'.$fmtpx->($r->{currency},$r->{sample}).'</span><span class="x-d-chg x-num"></span><span class="x-d-asof">Delayed end-of-day</span></div>'
      .'<div class="x-ranges" role="tablist">'
      .join('', map { '<button class="x-range'.($_ eq '1Y'?' active':'').'" data-range="'.$_.'">'.$_.'</button>' } qw(1D 1W 1M 3M 6M 1Y 5Y Max))
      .'</div>'
      .'<div class="x-chart" id="xChart"><svg class="x-chart-svg" width="100%" height="100%" preserveAspectRatio="none"></svg><div class="x-cross-label"></div></div>'
      .'<div class="x-stats">'.$stats.'</div>'
      .$metricPanel
      .'<p class="x-about">'.$about.'</p>'
      .$ledgerPanel
      .'<div class="x-actions"><a class="x-btn primary" href="/exchange/compare?a='.esc_attr($r->{slug}).'">Compare &#8599;</a>'.$entity_btn.'</div>'
      .'<p class="x-foot-note">Prices are delayed / end-of-day and shown for information only &mdash; not investment advice or an offer to trade.</p>'
      .'</section>'
      .'<script defer src="/assets/exchange.js?v='.$EXIXVER.'"></script>';
    my $dtitle = esc($r->{name})." (".esc($r->{ticker}).") \x{2014} The Exchange \x{2014} The Football Ledger";
    my $ddesc  = "Delayed share price, chart and key stats for ".esc($r->{name})." (".esc($r->{ticker})."), ".esc($r->{exchange}).", on The Football Ledger's Exchange.";
    utf8::encode($db); utf8::encode($dtitle); utf8::encode($ddesc);
    mkdir "exchange/".$r->{slug} unless -d "exchange/".$r->{slug};
    render_page(out=>"exchange/".$r->{slug}."/index.html", active=>"exchange",
      title=>$dtitle, desc=>$ddesc,
      canonical=>"/exchange/".$r->{slug}, body=>$db);
  }

  # ---- Compare tool: /exchange/compare ----
  my @opts = sort { lc($a->{name}) cmp lc($b->{name}) } grep { $_->{tradable} } @{$X->{constituents}};
  # Searchable universe for the type-ahead: every listed name + the benchmarks.
  my @uni;
  # The Football Ledger Index leads the universe so you can benchmark any name against football's own market.
  push @uni, { slug=>'fl-index', name=>'The Football Ledger Index', ticker=>'FL INDEX', cur=>'', px=>1000, kind=>'index', ex=>'Football Ledger' };
  push @uni, { slug=>'fl-clubs-index', name=>'FL Clubs Index', ticker=>'FL CLUBS', cur=>'', px=>1000, kind=>'index', ex=>'Football Ledger' };
  # Industry / segment indices — one per listed layer, so you can line industries up against each other.
  push @uni, { slug=>'fl-commercial-index', name=>'FL Commercial & Kit Index', ticker=>'FL COMMERCIAL', cur=>'', px=>1000, kind=>'index', ex=>'Football Ledger' };
  push @uni, { slug=>'fl-media-index', name=>'FL Media & Broadcasting Index', ticker=>'FL MEDIA', cur=>'', px=>1000, kind=>'index', ex=>'Football Ledger' };
  push @uni, { slug=>'fl-ftech-index', name=>'FL Football-Tech Index', ticker=>'FL FOOTBALL-TECH', cur=>'', px=>1000, kind=>'index', ex=>'Football Ledger' };
  push @uni, { slug=>'fl-venues-index', name=>'FL Stadium / Fan Experience Index', ticker=>'FL STADIUM', cur=>'', px=>1000, kind=>'index', ex=>'Football Ledger' };
  for my $r (@opts) { push @uni, { slug=>$r->{slug}, name=>$r->{name}, ticker=>$r->{ticker}, cur=>$r->{currency}, px=>$r->{sample}+0, kind=>'stock', ex=>$r->{exchange} }; }
  for my $b (@{$X->{benchmarks}}) { push @uni, { slug=>$b->{slug}, name=>$b->{name}, ticker=>$b->{ticker}, cur=>'', px=>$b->{sample}+0, kind=>'index', ex=>'Benchmark index' }; }
  my $unijson = JSON::PP->new->canonical->encode(\@uni);
  my @presets = (
    # A two-name head-to-head leads so the page loads a free comparison by
    # default and never pops the unlock gate unprompted on first paint.
    ['Man Utd vs the Index','manchester-united,fl-index'],
    ['Compare by segment','fl-index,fl-clubs-index,fl-commercial-index,fl-media-index,fl-ftech-index,fl-venues-index'],
    ['Football vs the market','fl-index,sp-500,ftse-100'],
    ['Clubs vs the market','fl-clubs-index,fl-index,sp-500'],
    ['Istanbul Three','galatasaray,fenerbahce,besiktas'],
    ['Lisbon giants','benfica,fc-porto,sporting-cp'],
    ['Danish league','fc-kobenhavn,brondby,aarhus-agf,aab-aalborg'],
    ['Betting giants','flutter,entain,draftkings,super-group'],
    ['Kit wars','adidas,nike,puma'],
    ['Clubs vs S&P 500','manchester-united,juventus,borussia-dortmund,sp-500'],
  );
  my $presets_html = join('', map { '<button class="x-preset" data-preset="'.$_->[1].'">'.esc($_->[0]).'</button>' } @presets);
  my $cbody =
    '<section class="x-wrap x-hero" style="padding-bottom:0">'
    .'<a class="x-back" href="/exchange" style="margin-top:0">&larr; The Exchange</a>'
    .'<h1 class="x-title" style="font-size:clamp(28px,3.6vw,40px)">Build a comparison</h1>'
    .'<p class="x-dek">Search and compare &mdash; clubs, kit makers, broadcasters, betting houses or a benchmark. Every line starts at <strong>1,000</strong> on the left, so the chart shows how much each has moved, not its price. Up to six.</p>'
    .'</section>'
    .'<section class="x-wrap">'.$subnav->('Compare').'</section>'
    .'<section class="x-wrap" data-x-compare>'
    .'<div class="x-cmp-searchbar"><input type="text" class="x-cmp-search" id="xCmpSearch" placeholder="Search any club, company or index to add&hellip;" autocomplete="off" aria-label="Search to add a company or index"><div class="x-cmp-results" id="xCmpResults" role="listbox"></div></div>'
    .'<div class="x-cmp-presets-row"><span class="x-cmp-presets-lab">Or start from a quick compare</span><div class="x-cmp-presets">'.$presets_html.'</div></div>'
    .'<div class="x-ranges" role="tablist">'.join('', map { '<button class="x-range'.($_ eq '1Y'?' active':'').'" data-range="'.$_.'">'.$_.'</button>' } qw(1W 1M 3M 6M 1Y 5Y Max)).'</div>'
    .'<div class="x-chart" id="xCmpChart"><svg class="x-chart-svg" width="100%" height="100%" preserveAspectRatio="none"></svg><div class="x-cross-label"></div></div>'
    .'<div class="x-cmp-legend" id="xCmpLegend"></div>'
    .'<div class="x-cmp-why" id="xCmpWhy"></div>'
    .'<p class="x-foot-note">Rebased to 1,000 at the start of the shared window, from delayed end-of-day prices &mdash; for information only, not investment advice.</p>'
    .'<script type="application/json" id="xCmpUniverse">'.$unijson.'</script>'
    .'</section>'
    # Soft email-gate. Two names are free for everyone; adding a third opens this.
    # Reuses /api/subscribe (single opt-in when Turnstile is on, else double
    # opt-in; honeypot + dedupe either way). The footer script injects the
    # Turnstile widget into .x-gate-form once a site key is set. Unlock is
    # remembered in localStorage so a returning visitor is never asked twice on
    # the same device. Enhancement only: if the script fails, nothing shows.
    .'<div class="x-gate-back" id="xGate"><div class="x-gate" role="dialog" aria-modal="true" aria-labelledby="xGateH">'
      .'<button type="button" class="x-gate-x" id="xGateX" aria-label="Close">&times;</button>'
      .'<p class="x-gate-eyebrow">The Exchange</p>'
      .'<h2 class="x-gate-h" id="xGateH">See the whole field</h2>'
      .'<p class="x-gate-p">Two names are on the house. Add your email to overlay up to six at once &mdash; and get <em>The Record</em>, our Monday brief on the business of football. One email, no password, and we won&rsquo;t ask again on this device.</p>'
      .'<form class="x-gate-form" id="xGateForm" novalidate>'
        .'<input type="text" class="x-gate-hp" id="xGateHp" name="company" tabindex="-1" autocomplete="off" aria-hidden="true">'
        .'<input type="email" class="x-gate-input" id="xGateEmail" placeholder="you@example.com" autocomplete="email" required aria-label="Your email">'
        .'<button type="submit" class="x-gate-btn" id="xGateBtn">Unlock the full compare</button>'
      .'</form>'
      .'<p class="x-gate-msg" id="xGateMsg" role="status" aria-live="polite"></p>'
      .'<p class="x-gate-note">One email, no password &mdash; we&rsquo;ll send a short welcome. No spam, unsubscribe any time.</p>'
    .'</div></div>'
    .'<script defer src="/assets/exchange.js?v='.$EXIXVER.'"></script>';
  utf8::encode($cbody);
  mkdir "exchange/compare" unless -d "exchange/compare";
  render_page(out=>"exchange/compare/index.html", active=>"exchange",
    title=>"Compare — The Exchange — The Football Ledger",
    desc=>"Overlay and compare the share-price performance of football's publicly-traded companies, rebased to a common start.",
    canonical=>"/exchange/compare", body=>$cbody);

  # ---- Fan Tokens: /exchange/fan-tokens (LIVE via CoinGecko, client-side) ----
  # Curated football-only CoinGecko ids (clubs + national teams + the Chiliz
  # platform token). Live and free — CoinGecko's public API is display-licensed
  # with attribution, so this section is genuinely live without a paid feed.
  my @ftids = qw(
    chiliz fc-barcelona-fan-token paris-saint-germain-fan-token juventus-fan-token
    manchester-city-fan-token ac-milan-fan-token inter-milan-fan-token arsenal-fan-token
    atletico-madrid as-roma-fan-token lazio-fan-token napoli-fan-token tottenham-hotspur-fc-fan-token
    aston-villa-fan-token everton-fan-token sevilla-fan-token valencia-cf-fan-token
    as-monaco-fan-token olympique-de-marseille-fan-token sl-benfica-fan-token fc-porto
    galatasaray-fan-token fenerbahce-token trabzonspor-fan-token samsunspor-fan-token
    alanyaspor-fan-token goztepe-s-k-fan-token istanbul-basaksehir-fan-token
    flamengo-fan-token s-c-corinthians-fan-token palmeiras-fan-token sao-paulo-fc-fan-token
    vasco-da-gama-fan-token fluminense-fc-fan-token sc-internacional-fan-token
    clube-atletico-mineiro-fan-token esporte-clube-bahia-fan-token tigres-fan-token
    legia-warsaw-fan-token young-boys-fan-token sint-truidense-voetbalvereniging-fan-token
    argentine-football-association-fan-token portugal-national-team-fan-token
    spain-national-fan-token italian-national-football-team-fan-token belgium-fan-token
    scotland-fan-token croatian-ff-fan-token persija-fan-token luka-modric
  );
  my $ftids_json = JSON::PP->new->canonical->encode(\@ftids);
  my $ftbody =
    '<section class="x-wrap x-hero" style="padding-bottom:0">'
    .'<a class="x-back" href="/exchange" style="margin-top:0">&larr; The Exchange</a>'
    .'<div class="x-eyebrow">The Exchange &middot; Fan Tokens</div>'
    .'<h1 class="x-title">Football&rsquo;s <em>fan tokens.</em></h1>'
    .'<p class="x-dek">Socios &amp; Chiliz fan tokens let clubs sell supporters a vote in minor decisions &mdash; and a tradable stake in the club&rsquo;s fan economy.</p>'
    .'</section>'
    .'<section class="x-wrap">'.$subnav->('Fan Tokens').'</section>'
    .'<section class="x-wrap" data-x-fantokens>'
    .'<div class="x-ft-status" id="xFtStatus">Loading live fan-token prices&hellip;</div>'
    .'<div class="x-ftc" id="xFtCompare" hidden>'
      .'<div class="x-ftc-head">'
        .'<span class="x-ftc-title">Comparing <span class="x-ftc-hint">&mdash; rebased to 100, up to five</span></span>'
        .'<div class="x-ftc-ranges x-ranges">'.join('', map { '<button class="x-range'.($_->[1] eq '1Y'?' active':'').'" data-days="'.$_->[0].'">'.$_->[1].'</button>' } (['30','1M'],['90','3M'],['365','1Y'])).'</div>'
        .'<button class="x-ftc-clear" id="xFtcClear" type="button">Clear</button>'
      .'</div>'
      .'<div class="x-ft-chart x-chart x-chart-sm" id="xFtcChart"><svg class="x-chart-svg" width="100%" height="100%" preserveAspectRatio="none"></svg><div class="x-cross-label"></div></div>'
      .'<div class="x-ftc-legend" id="xFtcLegend"></div>'
    .'</div>'
    .'<p class="x-ft-hint" id="xFtHint" hidden>Tap a token for its price history &mdash; or tick the boxes to compare tokens head-to-head.</p>'
    .'<table class="x-table" id="xFtTable" hidden><thead><tr><th class="l">Token</th><th>Price</th><th>24h</th><th class="hide-sm">Market cap</th></tr></thead><tbody></tbody></table>'
    .'<p class="x-foot-note">Fan tokens are volatile crypto assets &mdash; a supporter-engagement product, not equity or ownership in the club. For information only, not investment advice. Live prices and logos by CoinGecko.</p>'
    .'<script type="application/json" id="xFtIds">'.$ftids_json.'</script>'
    .'</section>'
    .'<script defer src="/assets/exchange.js?v='.$EXIXVER.'"></script>';
  utf8::encode($ftbody);
  mkdir "exchange/fan-tokens" unless -d "exchange/fan-tokens";
  render_page(out=>"exchange/fan-tokens/index.html", active=>"exchange",
    title=>"Fan Tokens — The Exchange — The Football Ledger",
    desc=>"Live prices for football's Socios/Chiliz fan tokens — clubs and national teams — on The Football Ledger's Exchange.",
    canonical=>"/exchange/fan-tokens", body=>$ftbody);
}

# ============================================================
#  BRIEFING (landing + issues), SEARCH, 404
# ============================================================
my @briefs;
if ($cj =~ /"briefings":\s*\[(.*?)\]\s*\}/s) {
  my $b=$1;
  while ($b =~ /\{([^{}]*)\}/g) { my $o=$1; my %r;
    $r{title}=($o=~/"title":"([^"]*)"/)?$1:'';
    $r{date}=($o=~/"date":"([^"]*)"/)?$1:'';
    $r{url}=($o=~/"url":"([^"]*)"/)?$1:'';
    $r{dek}=($o=~/"dek":"([^"]*)"/)?$1:'';
    push @briefs,\%r if $r{url};
  }
}
@briefs = sort { $b->{date} cmp $a->{date} } @briefs;

# --- Briefing landing — the issue list is rendered client-side from
#     content/briefings.json so /api/publish can add an issue by prepending one
#     manifest entry (no rebuild of this prebuilt index needed). ---
my $bl = slurp("redesign/pages/briefing.html");
render_page(out=>"record/index.html", active=>"briefing",
  title=>"The Record — The Football Ledger",
  desc=>"The Record — the searchable weekly record of what is moving in the business of football, week to week. Each issue explains the week's money stories and ends on the question that matters next.",
  canonical=>"/record", body=>$bl);

# --- Briefing issues (reskin from preserved source) ---
my %BRIEF_SEARCH;
sub jsstr { my ($s)=@_; $s//=''; $s =~ s/\\/\\\\/g; $s =~ s/"/\\"/g; $s =~ s/[\x00-\x1f]/ /g; return '"'.$s.'"'; }
sub build_briefing {
  my ($r)=@_;
  my $file = (split m{/}, $r->{url})[-1];
  my $src = "redesign/src-briefing/$file";
  return unless -e $src;
  my $raw = slurp($src);
  # breadcrumb from eyebrow
  my $eye = ($raw =~ /<div class="issue-eyebrow">(.*?)<\/div>/s) ? $1 : 'The Record';
  $eye =~ s/\s+/ /g; $eye =~ s/^\s+|\s+$//g;
  my @ep = split /\s*·\s*/, $eye;
  my $bc = '<b>'.esc(shift @ep).'</b>'.(@ep?' · '.esc(join(' · ',@ep)):'');
  # title / deck
  my $title = ($raw =~ /<h1 class="issue-title">(.*?)<\/h1>/s) ? $1 : esc($r->{title});
  $title =~ s/^\s+|\s+$//g;
  my $deck = ($raw =~ /<p class="issue-deck">(.*?)<\/p>/s) ? $1 : esc($r->{dek});
  $deck =~ s/^\s+|\s+$//g;
  # meta pairs
  my @meta;
  if ($raw =~ /<div class="issue-meta">(.*?)<\/div>/s) { my $m=$1;
    while ($m =~ /<span>(.*?)<\/span>/gs) { my $s=$1;
      if ($s =~ /^(.*?)·\s*<strong>(.*?)<\/strong>/s) { my ($k,$v)=($1,$2); $k=~s/\s+$//; push @meta,[$k,$v]; }
    }
  }
  my @micons = ($ICO_CLOCK, '<path d="M4 6h16M4 12h16M4 18h10"/>', $ICO_CAL);
  my $metastrip = '';
  for my $i (0..$#meta) { my ($k,$v)=@{$meta[$i]};
    $metastrip .= '<div class="art-meta-cell"><svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.4">'.($micons[$i]||$ICO_TAG).'</svg><span><span class="amc-k">'.esc($k).'</span><br><span class="amc-v">'.esc($v).'</span></span></div>';
  }
  my $info_rows = join('', map { '<div class="art-info-row">'.esc($_->[0]).' <b>'.esc($_->[1]).'</b></div>' } @meta);
  # TOC from toc-item strong labels
  my @toc; while ($raw =~ /<div class="toc-item">.*?<div class="toc-item-text"><strong>(.*?)<\/strong>/gs) { push @toc,$1; }
  my $ti=0;
  my $toc_html = join("\n          ", map { $ti++; '<li><a class="toc-link" href="#story'.$ti.'"><span class="toc-num">'.sprintf('%02d',$ti).'</span><span>'.$_.'</span></a></li>' } @toc);
  # stories, with ids for anchors
  my $stories = ($raw =~ /(<section class="stories">.*?<\/section>)/s) ? $1 : '';
  my $si=0; $stories =~ s/<article class="story">/'<article id="story'.(++$si).'" class="story">'/ge;
  (my $t=$r->{title}) =~ s/\s*—\s*The (?:Briefing|Record).*$//;

  my $body = <<"HTML";
<div class="art-wrap">
  <div class="art-grid">
    <aside class="art-side">
      <a class="art-back" href="/record"><span class="arw" style="transform:rotate(180deg);display:inline-block">→</span> Back to The Record</a>
      <div class="art-block art-block--toc">
        <div class="art-side-label">In this issue</div>
        <ul class="toc-list">
          $toc_html
        </ul>
      </div>
      <div class="art-block">
        <div class="art-side-label">Issue info</div>
        $info_rows
      </div>
      <div class="fr-news">
        <h4>Stay ahead of the game.</h4>
        <p>Join thousands of leaders shaping the business of football.</p>
        <form onsubmit="return false"><input type="email" placeholder="Your email" aria-label="Your email"><button type="submit">Subscribe to newsletter</button></form>
      </div>
    </aside>
    <article class="art-main">
      <div class="art-breadcrumb">$bc</div>
      <h1 class="art-title">$title</h1>
      <p class="art-standfirst">$deck</p>
      <div class="art-metastrip">$metastrip</div>
      $stories
    </article>
  </div>
</div>
<script>
(function(){
  var links=[].slice.call(document.querySelectorAll('.toc-link'));
  var secs=links.map(function(l){return document.getElementById(l.getAttribute('href').slice(1));}).filter(Boolean);
  if(!secs.length) return;
  var obs=new IntersectionObserver(function(es){es.forEach(function(e){if(e.isIntersecting){var id=e.target.id;links.forEach(function(l){l.classList.toggle('active',l.getAttribute('href')==='#'+id);});}});},{rootMargin:'-90px 0px -70% 0px',threshold:0});
  secs.forEach(function(s){obs.observe(s);});
})();
</script>
HTML
  (my $slug = $file) =~ s/\.html$//;
  # Index the STORY BODIES only (not the title/deck opening) so search results
  # surface and snippet the actual content where a term appears.
  my $stext = $stories; $stext =~ s/<[^>]+>/ /g; $stext =~ s/&[a-z#0-9]+;/ /g; $stext =~ s/\s+/ /g; $stext =~ s/^\s+|\s+$//g;
  $BRIEF_SEARCH{$slug} = $stext;
  render_page(out=>"record/$file", active=>"briefing",
    title=>$t." — The Record · The Football Ledger",
    desc=>$r->{dek}//$t, canonical=>$r->{url}, body=>$body);
}
build_briefing($_) for @briefs;
spit("content/briefing-search.js", "window.FL_BRIEFING_SEARCH={".join(",", map { jsstr($_).":".jsstr($BRIEF_SEARCH{$_}) } sort keys %BRIEF_SEARCH)."};\n");

# --- Search ---
render_page(out=>"search.html", active=>"",
  title=>"Search — The Football Ledger",
  desc=>"Search The Football Ledger archive — articles, entity profiles, and briefings across the business of football.",
  canonical=>"/search", body=>slurp("redesign/pages/search.html"));

# --- 404 ---
render_page(out=>"404.html", active=>"",
  title=>"Page not found — The Football Ledger",
  desc=>"The page you're looking for isn't here.",
  canonical=>"/404", body=>slurp("redesign/pages/404.html"));

print "done.\n";
