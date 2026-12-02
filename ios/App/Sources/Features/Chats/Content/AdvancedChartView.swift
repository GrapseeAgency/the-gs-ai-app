import SwiftUI
import Foundation

// Native geometry, prepared away from SwiftUI's main actor. Plot coordinates
// are normalized; resizing, rotation and split-view changes never mutate data.
let advancedNativeChartTypesIOS: Set<String> = [
    "histogram", "quadrant", "radar", "funnel", "boxplot", "violin",
    "treemap", "bullet", "wordcloud", "parallel", "depth", "contour",
    "network", "force", "sankey", "chord", "sunburst", "dendrogram"
]

private struct AdvancedChartInputIOS: @unchecked Sendable {
    let type: String
    let object: [String: Any]
}

private struct PlotObservationIOS: Identifiable, Sendable {
    let id: Int
    let title: String
    let detail: String
    let anchor: CGPoint
    let hue: Int
    var weight: Double = 1
}

private enum PlotPrimitiveIOS: Sendable {
    case line([CGPoint], Int, CGFloat)
    case polygon([CGPoint], Int, Double)
    case rectangle(CGRect, Int, Double)
    case dot(CGPoint, Int, CGFloat)
}

private struct AdvancedPlotIOS: Sendable {
    var marks: [PlotPrimitiveIOS] = []
    var rows: [PlotObservationIOS] = []
    var minimumWidth: CGFloat = 280
    var height: CGFloat = 240
    var radial = false
    var wordCloud = false
    var note = ""

    mutating func row(_ title: String, _ detail: String, _ p: CGPoint, _ hue: Int, weight: Double = 1) {
        rows.append(PlotObservationIOS(id: rows.count, title: title, detail: detail, anchor: p, hue: hue, weight: weight))
    }
}

private struct PlotSeriesIOS {
    let name: String
    let points: [[Double]]
}

private enum AdvancedChartBuilderIOS {
    static func number(_ value: Any?) -> Double? {
        guard let n = chartValueIOS(value), n.isFinite, abs(n) <= 1e100 else { return nil }
        return n
    }
    static func name(_ object: [String: Any], _ keys: [String], fallback: String = "") -> String {
        for key in keys {
            if let s = object[key] as? String, !s.isEmpty { return s }
        }
        return fallback
    }
    static func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }
    static func format(_ n: Double) -> String { String(format: "%.6g", n) }
    static func labels(_ obj: [String: Any]) -> [String] { obj["labels"] as? [String] ?? [] }
    static func label(_ labels: [String], _ i: Int) -> String {
        labels.indices.contains(i) ? labels[i] : "Observation \(i+1)"
    }
    static func pair(_ input: Any) -> [Double]? {
        if let values = input as? [Any] {
            let numbers = values.compactMap { number($0) }
            return values.count == numbers.count && !numbers.isEmpty ? numbers : nil
        }
        return number(input).map { [$0] }
    }
    static func series(_ obj: [String: Any], key: String = "data") -> [PlotSeriesIOS]? {
        let raw: [[String: Any]]
        if let list = obj["series"] as? [[String: Any]] { raw = list }
        else if let data = (obj["data"] ?? obj["values"]) as? [Any] { raw = [[key: data]] }
        else { return nil }
        guard !raw.isEmpty, raw.count <= 16 else { return nil }
        var result: [PlotSeriesIOS] = []
        for (i, s) in raw.enumerated() {
            guard let data = s[key] as? [Any], !data.isEmpty, data.count <= 400 else { return nil }
            var points: [[Double]] = []
            for (j, value) in data.enumerated() {
                if let p = pair(value) {
                    points.append(p.count == 1 && key == "data" ? [Double(j), p[0]] : p)
                } else if key == "data", let n = chartObservationValueIOS(value), n.isFinite, abs(n) <= 1e100 {
                    points.append([Double(j), n])
                } else { return nil }
            }
            result.append(PlotSeriesIOS(name: name(s, ["name", "label"], fallback: "Series \(i+1)"), points: points))
        }
        return result
    }
    static func range(_ values: [Double]) -> ClosedRange<Double> {
        let lo = values.min() ?? 0, hi = values.max() ?? 1
        if hi > lo { return lo...hi }
        let pad = max(1, abs(lo) * 0.05)
        return (lo-pad)...(hi+pad)
    }
    static func fraction(_ n: Double, _ domain: ClosedRange<Double>) -> Double {
        min(1, max(0, (n-domain.lowerBound)/(domain.upperBound-domain.lowerBound)))
    }
    static func graphPoint(_ x: Double, _ y: Double, _ xr: ClosedRange<Double>, _ yr: ClosedRange<Double>) -> CGPoint {
        point(0.08 + 0.84*fraction(x,xr), 0.92 - 0.84*fraction(y,yr))
    }
    static func polar(_ angle: Double, _ radius: Double) -> CGPoint {
        point(0.5 + radius*cos(angle), 0.5 + radius*sin(angle))
    }
    static func grid(_ plot: inout AdvancedPlotIOS) {
        for i in 0...4 {
            let y = 0.08 + 0.84 * Double(i)/4
            plot.marks.append(.line([point(0.08,y),point(0.92,y)], -1, 0.75))
        }
    }
    static func axisNote(_ domain: ClosedRange<Double>, unit: String) -> String {
        "Value range: \(format(domain.lowerBound)) – \(format(domain.upperBound))" + (unit.isEmpty ? "" : " \(unit)")
    }
    static func build(_ input: AdvancedChartInputIOS) -> AdvancedPlotIOS? {
        let obj = input.object, type = input.type
        switch type {
        case "network", "force", "sankey", "chord": return graph(obj, type: type)
        case "sunburst", "dendrogram": return tree(obj, type: type)
        case "contour": return contour(obj)
        case "depth": return depth(obj)
        case "bullet", "wordcloud": return items(obj, type: type)
        case "parallel": return parallel(obj)
        default: return numeric(obj, type: type)
        }
    }

    static func numeric(_ obj: [String: Any], type: String) -> AdvancedPlotIOS? {
        guard let series = series(obj), series.allSatisfy({ $0.points.allSatisfy { $0.count == 2 } }) else { return nil }
        let labels = labels(obj), unit = obj["unit"] as? String ?? ""
        let all = series.flatMap(\.points)
        let values = all.map { $0[1] }
        var plot = AdvancedPlotIOS()
        let yr = range(values)
        switch type {
        case "histogram":
            // Explicit bins/counts, not invented observations.
            guard series.count == 1, values.allSatisfy({ $0 >= 0 }) else { return nil }
            let bins = series[0].points
            let sorted = bins.enumerated().sorted { $0.element[0] < $1.element[0] }
            guard Set(bins.map { $0[0] }).count == bins.count else { return nil }
            let top = max(values.max() ?? 0, 1)
            plot.minimumWidth = min(1400, max(280, CGFloat(bins.count)*30))
            grid(&plot)
            for (slot, entry) in sorted.enumerated() {
                let x = 0.08 + 0.84*Double(slot)/Double(bins.count)
                let width = 0.84/Double(bins.count)
                let h = 0.84*entry.element[1]/top
                plot.marks.append(.rectangle(CGRect(x:x,y:0.92-h,width:width*0.98,height:h),0,0.88))
                plot.row(labels.indices.contains(entry.offset) ? labels[entry.offset] : "Bin \(format(entry.element[0]))", format(entry.element[1]),point(x+width/2,0.92-h/2),0)
            }
            plot.note = "Supplied bins • Count range 0 – \(format(top))"
        case "quadrant":
            let xr = range(all.map { $0[0] })
            grid(&plot)
            plot.marks.append(.line([point(0.5,0.08),point(0.5,0.92)],-1,1.3))
            plot.marks.append(.line([point(0.08,0.5),point(0.92,0.5)],-1,1.3))
            for (i,s) in series.enumerated() {
                for (j,p) in s.points.enumerated() {
                    let at = graphPoint(p[0],p[1],xr,yr)
                    plot.marks.append(.dot(at,i,4))
                    plot.row("\(s.name) · \(label(labels,j))","x \(format(p[0])), y \(format(p[1]))",at,i)
                }
            }
            plot.note = "Quadrant boundaries at axis midranges • x \(format(xr.lowerBound)) – \(format(xr.upperBound)); y \(format(yr.lowerBound)) – \(format(yr.upperBound))"
        case "radar":
            let count = series[0].points.count
            guard count >= 3, count <= 40, series.allSatisfy({ $0.points.count == count }), values.allSatisfy({ $0 >= 0 }), let maximum = values.max(), maximum > 0 else { return nil }
            plot.radial = true
            plot.height = 280
            for ring in 1...4 {
                let vertices = (0...count).map { polar(-Double.pi/2 + 2*Double.pi*Double($0)/Double(count),0.42*Double(ring)/4) }
                plot.marks.append(.line(vertices,-1,0.8))
            }
            for i in 0..<count { plot.marks.append(.line([point(0.5,0.5),polar(-Double.pi/2+2*Double.pi*Double(i)/Double(count),0.42)],-1,0.8)) }
            for (i,s) in series.enumerated() {
                let vertices = s.points.enumerated().map { polar(-Double.pi/2+2*Double.pi*Double($0.offset)/Double(count),0.42*$0.element[1]/maximum) }
                plot.marks.append(.polygon(vertices,i,0.15))
                plot.marks.append(.line(vertices+[vertices[0]],i,2))
                for (j,p) in vertices.enumerated() {
                    plot.marks.append(.dot(p,i,3))
                    plot.row("\(s.name) · \(label(labels,j))",format(s.points[j][1]),p,i)
                }
            }
            plot.note = "Shared scale 0 – \(format(maximum))"
        case "funnel":
            guard series.count == 1, values.allSatisfy({ $0 >= 0 }), let maximum = values.max(), maximum > 0 else { return nil }
            plot.height = min(1200,max(220,CGFloat(values.count)*34))
            let step = 0.88/Double(values.count)
            for (i,v) in values.enumerated() {
                let w = 0.90*v/maximum, y = 0.06+Double(i)*step
                plot.marks.append(.rectangle(CGRect(x:0.5-w/2,y:y,width:w,height:step*0.83),i,0.88))
                plot.row(label(labels,i),"\(format(v)) · \(format(v/maximum*100))% of largest stage",point(0.5,y+step/2),i)
            }
            plot.note = "Stage widths proportional to supplied values."
        case "treemap":
            guard series.count == 1, values.allSatisfy({ $0 >= 0 }), values.reduce(0,+)>0 else { return nil }
            let entries = values.enumerated().filter { $0.element > 0 }.map { ($0.offset,$0.element) }
            func divide(_ entries: [(Int,Double)], _ rect: CGRect) {
                guard !entries.isEmpty else { return }
                if entries.count == 1 {
                    let e = entries[0]
                    plot.marks.append(.rectangle(rect.insetBy(dx:min(0.002,rect.width/4),dy:min(0.002,rect.height/4)),e.0,0.88))
                    plot.row(label(labels,e.0),format(e.1),CGPoint(x:rect.midX,y:rect.midY),e.0)
                    return
                }
                let total = entries.reduce(0) { $0+$1.1 }
                var split = 1, running = entries[0].1
                while split < entries.count-1 && running < total/2 { running += entries[split].1; split += 1 }
                let f = CGFloat(running/total)
                if rect.width >= rect.height {
                    let w = rect.width*f
                    divide(Array(entries[..<split]),CGRect(x:rect.minX,y:rect.minY,width:w,height:rect.height))
                    divide(Array(entries[split...]),CGRect(x:rect.minX+w,y:rect.minY,width:rect.width-w,height:rect.height))
                } else {
                    let h = rect.height*f
                    divide(Array(entries[..<split]),CGRect(x:rect.minX,y:rect.minY,width:rect.width,height:h))
                    divide(Array(entries[split...]),CGRect(x:rect.minX,y:rect.minY+h,width:rect.width,height:rect.height-h))
                }
            }
            divide(entries.sorted { $0.1 > $1.1 },CGRect(x:0.02,y:0.02,width:0.96,height:0.96))
            for (i,v) in values.enumerated() where v == 0 { plot.row(label(labels,i),"0 · no area",point(0,0),i) }
            plot.note = "Tile area is proportional to value."
        case "boxplot", "violin":
            let count = series.count
            plot.minimumWidth = max(280,CGFloat(count)*84)
            plot.height = 280
            grid(&plot)
            func quantile(_ sorted:[Double],_ fraction:Double)->Double {
                let pos=Double(sorted.count-1)*fraction, i=Int(pos), j=min(sorted.count-1,i+1)
                return sorted[i]+(sorted[j]-sorted[i])*(pos-Double(i))
            }
            for (i,s) in series.enumerated() {
                let samples=s.points.map{$0[1]}.sorted()
                guard let lo=samples.first,let hi=samples.last else{return nil}
                let median=quantile(samples,0.5),q1=quantile(samples,0.25),q3=quantile(samples,0.75)
                let x=0.08+0.84*(Double(i)+0.5)/Double(count), half=0.30*0.84/Double(count)
                func y(_ v:Double)->Double{0.92-0.84*fraction(v,yr)}
                if type == "boxplot" {
                    plot.marks.append(.line([point(x,y(lo)),point(x,y(hi))],i,1.5))
                    plot.marks.append(.line([point(x-half/2,y(lo)),point(x+half/2,y(lo))],i,1.5))
                    plot.marks.append(.line([point(x-half/2,y(hi)),point(x+half/2,y(hi))],i,1.5))
                    plot.marks.append(.rectangle(CGRect(x:x-half,y:y(q3),width:half*2,height:max(0.003,y(q1)-y(q3))),i,0.35))
                } else {
                    // KDE on a common, supplied-value axis, with one bandwidth per series.
                    let mean=samples.reduce(0,+)/Double(samples.count)
                    let sd=sqrt(samples.reduce(0){$0+pow($1-mean,2)}/Double(samples.count))
                    let bandwidth=max((yr.upperBound-yr.lowerBound)*0.015,1.06*sd*pow(Double(samples.count),-0.2))
                    let levels=(0...48).map{yr.lowerBound+(yr.upperBound-yr.lowerBound)*Double($0)/48}
                    let density=levels.map{v in samples.reduce(0){$0+exp(-0.5*pow((v-$1)/bandwidth,2))}}
                    let peak=max(density.max() ?? 0,1e-12)
                    let left=zip(levels,density).map{point(x-half*$0.1/peak,y($0.0))}
                    let right=zip(levels,density).reversed().map{point(x+half*$0.1/peak,y($0.0))}
                    plot.marks.append(.polygon(left+right,i,0.55))
                }
                plot.marks.append(.line([point(x-half,y(median)),point(x+half,y(median))],i,2))
                plot.row(s.name,"n \(samples.count) · min \(format(lo)) · Q1 \(format(q1)) · median \(format(median)) · Q3 \(format(q3)) · max \(format(hi))",point(x,y(median)),i)
            }
            plot.note=axisNote(yr,unit:unit)+(type == "violin" ? " • Kernel density estimated from supplied samples." : " • Whiskers show sample minimum and maximum.")
        default:return nil
        }
        return plot
    }

    static func items(_ obj:[String:Any],type:String)->AdvancedPlotIOS? {
        guard let items=(obj["items"] ?? obj["words"]) as? [[String:Any]],!items.isEmpty,items.count<=200 else{return nil}
        var plot=AdvancedPlotIOS()
        if type == "wordcloud" {
            plot.wordCloud=true
            for (i,item) in items.enumerated() {
                guard let weight=number(item["weight"] ?? item["value"]),weight>=0 else{return nil}
                let title=name(item,["text","label","word"])
                guard !title.isEmpty else{return nil}
                plot.row(title,format(weight),point(0.5,0.5),i,weight:weight)
            }
            return plot
        }
        plot.height=min(1100,max(200,CGFloat(items.count)*40))
        let step=0.90/Double(items.count)
        for (i,item) in items.enumerated() {
            guard let value=number(item["value"]),value>=0 else{return nil}
            let target=number(item["target"])
            if let target,target<0{return nil}
            let rawRanges=item["ranges"] as? [[Any]] ?? []
            var ranges:[[Double]]=[]
            for raw in rawRanges {
                guard let r=pair(raw),r.count==2,r[0]>=0,r[1]>=r[0] else{return nil}
                ranges.append(r)
            }
            let maxValue=max(1,number(item["max"]) ?? 0,value,target ?? 0,ranges.map{$0[1]}.max() ?? 0)
            let y=0.05+Double(i)*step
            for (j,r) in ranges.enumerated() {
                plot.marks.append(.rectangle(CGRect(x:0.05+0.9*r[0]/maxValue,y:y,width:0.9*(r[1]-r[0])/maxValue,height:step*0.7),i,min(0.65,0.15+Double(j)*0.12)))
            }
            plot.marks.append(.rectangle(CGRect(x:0.05,y:y+step*0.20,width:0.9*value/maxValue,height:step*0.30),i,0.95))
            if let target {let x=0.05+0.9*target/maxValue;plot.marks.append(.line([point(x,y),point(x,y+step*0.7)],-2,2))}
            plot.row(name(item,["label","text"],fallback:"Measure \(i+1)"),"Actual \(format(value))"+(target.map{" · Target \(format($0))"} ?? "")+" · Scale \(format(maxValue))",point(0.05+0.45*value/maxValue,y+step*0.35),i)
        }
        return plot
    }

    static func parallel(_ obj:[String:Any])->AdvancedPlotIOS? {
        guard let axes=obj["axes"] as? [String],axes.count>=3,axes.count<=24,
              let raw=obj["series"] as? [[String:Any]],!raw.isEmpty,raw.count<=100 else{return nil}
        var lines:[(String,[Double])]=[]
        for (i,s) in raw.enumerated() {
            guard let input=s["values"] as? [Any],input.count==axes.count else{return nil}
            let vals=input.compactMap{number($0)}
            guard vals.count==axes.count else{return nil}
            lines.append((name(s,["name","label"],fallback:"Series \(i+1)"),vals))
        }
        let domains=axes.indices.map{i in range(lines.map{$0.1[i]})}
        var plot=AdvancedPlotIOS()
        plot.minimumWidth=max(280,CGFloat(axes.count)*76)
        for i in axes.indices {
            let x=0.08+0.84*Double(i)/Double(axes.count-1)
            plot.marks.append(.line([point(x,0.08),point(x,0.92)],-1,1))
        }
        for (i,line) in lines.enumerated() {
            let points=line.1.enumerated().map{point(0.08+0.84*Double($0.offset)/Double(axes.count-1),0.92-0.84*fraction($0.element,domains[$0.offset]))}
            plot.marks.append(.line(points,i,2))
            for (j,p) in points.enumerated(){plot.marks.append(.dot(p,i,3));plot.row("\(line.0) · \(axes[j])",format(line.1[j]),p,i)}
        }
        plot.note="Independent scales • "+axes.indices.map{"\(axes[$0]): \(format(domains[$0].lowerBound))–\(format(domains[$0].upperBound))"}.joined(separator:" · ")
        return plot
    }

    static func depth(_ obj:[String:Any])->AdvancedPlotIOS? {
        var books:[(String,[[Double]])]=[]
        for key in ["bids","asks"] {
            let raw=obj[key] as? [Any] ?? []
            var orders:[[Double]]=[]
            for item in raw {
                guard let p=pair(item),p.count==2,p[1]>=0 else{return nil}
                orders.append(p)
            }
            if !orders.isEmpty{books.append((key,orders.sorted{key=="bids" ? $0[0]>$1[0]:$0[0]<$1[0]}))}
        }
        guard !books.isEmpty else{return nil}
        let xr=range(books.flatMap{$0.1.map{$0[0]}})
        let maximum=max(1,books.map{$0.1.reduce(0){$0+$1[1]}}.max() ?? 1)
        var plot=AdvancedPlotIOS();grid(&plot)
        for (i,book) in books.enumerated() {
            var cumulative=0.0,previous:CGPoint?,points:[CGPoint]=[]
            for p in book.1 {
                cumulative+=p[1]
                let at=graphPoint(p[0],cumulative,xr,0...maximum)
                if let previous{points.append(CGPoint(x:at.x,y:previous.y))}
                points.append(at);previous=at
                plot.row("\(book.0.capitalized) · \(format(p[0]))","Size \(format(p[1])) · Cumulative \(format(cumulative))",at,i)
            }
            if let first=points.first,let last=points.last{
                plot.marks.append(.polygon([CGPoint(x:first.x,y:0.92)]+points+[CGPoint(x:last.x,y:0.92)],i,0.18))
                plot.marks.append(.line(points,i,2))
            }
        }
        plot.note="Cumulative order-book depth • Price \(format(xr.lowerBound)) – \(format(xr.upperBound))"
        return plot
    }

    static func contour(_ obj:[String:Any])->AdvancedPlotIOS? {
        guard let raw=obj["points"] as? [Any],raw.count>=4,raw.count<=2500 else{return nil}
        var points:[[Double]]=[]
        for item in raw{guard let p=pair(item),p.count==3 else{return nil};points.append(p)}
        let xs=Array(Set(points.map{$0[0]})).sorted(),ys=Array(Set(points.map{$0[1]})).sorted()
        guard xs.count>=2,ys.count>=2,xs.count*ys.count<=10000 else{return nil}
        var grid:[Double:[Double:Double]]=[:]
        for p in points {if grid[p[0]]?[p[1]] != nil{return nil};grid[p[0],default:[:]][p[1]]=p[2]}
        let xr=range(xs),yr=range(ys),zr=range(points.map{$0[2]})
        let levels=min(12,max(3,Int(number(obj["levels"])?.clamped(to:3...12) ?? 6)))
        var plot=AdvancedPlotIOS();plot.height=280
        var complete=0
        for j in 0..<(ys.count-1){for i in 0..<(xs.count-1){
            let corners=[(xs[i],ys[j]),(xs[i+1],ys[j]),(xs[i+1],ys[j+1]),(xs[i],ys[j+1])]
            let zs=corners.compactMap{grid[$0.0]?[$0.1]}
            guard zs.count==4 else{continue}
            complete+=1
            let ps=corners.map{graphPoint($0.0,$0.1,xr,yr)}
            let average=zs.reduce(0,+)/4
            plot.marks.append(.polygon(ps,0,0.08+0.45*fraction(average,zr)))
            for k in 1...levels {
                let level=zr.lowerBound+(zr.upperBound-zr.lowerBound)*Double(k)/Double(levels+1)
                var crossings:[CGPoint]=[]
                for a in 0..<4 {
                    let b=(a+1)%4,za=zs[a],zb=zs[b]
                    if (za<level && zb>=level)||(zb<level && za>=level) {
                        let f=CGFloat((level-za)/(zb-za))
                        crossings.append(CGPoint(x:ps[a].x+(ps[b].x-ps[a].x)*f,y:ps[a].y+(ps[b].y-ps[a].y)*f))
                    }
                }
                if crossings.count==2 {plot.marks.append(.line(crossings,k,1))}
                else if crossings.count==4 {
                    // Resolve saddle ambiguity from the observed corner mean.
                    let shift=average>=level ? 0:1
                    for a in stride(from:0,to:4,by:2){plot.marks.append(.line([crossings[(a+shift)%4],crossings[(a+shift+1)%4]],k,1))}
                }
            }
        }}
        guard complete>0 else{return nil}
        for p in points{plot.row("x \(format(p[0])), y \(format(p[1]))","z \(format(p[2]))",graphPoint(p[0],p[1],xr,yr),0)}
        plot.note="Contour levels \(levels) · z \(format(zr.lowerBound))–\(format(zr.upperBound)). Missing grid cells are not interpolated."
        return plot
    }

    private struct Edge {
        let from:Int
        let to:Int
        let weight:Double
    }
    static func graph(_ obj:[String:Any],type:String)->AdvancedPlotIOS? {
        var names:[String]=[],ids:[String]=[],edges:[Edge]=[]
        if type=="chord" {
            names=labels(obj);ids=names
            guard names.count>=2,names.count<=60,Set(names).count==names.count,let source=series(obj),source.count<=names.count else{return nil}
            for (i,s) in source.enumerated(){for p in s.points{
                guard p.count==2,p[0]>=0,p[0]<Double(names.count),p[0].rounded()==p[0],p[1]>=0 else{return nil}
                if p[1]>0{edges.append(Edge(from:i,to:Int(p[0]),weight:p[1]))}
            }}
        } else {
            guard let nodes=obj["nodes"] as? [Any],!nodes.isEmpty,nodes.count<=60 else{return nil}
            for raw in nodes {
                if let text=raw as? String{ids.append(text);names.append(text)}
                else if let item=raw as? [String:Any]{
                    let id=name(item,["id","label"])
                    guard !id.isEmpty else{return nil}
                    ids.append(id);names.append(name(item,["label","id"]))
                }else{return nil}
            }
            guard Set(ids).count==ids.count else{return nil}
            let lookup=Dictionary(uniqueKeysWithValues:ids.enumerated().map{($0.element,$0.offset)})
            guard let links=(obj["links"] ?? obj["edges"]) as? [Any],!links.isEmpty,links.count<=300 else{return nil}
            for raw in links{
                let from:String,to:String,weight:Double
                if let item=raw as? [String:Any]{
                    from=name(item,["source"]);to=name(item,["target"])
                    if let v=item["value"] ?? item["weight"]{guard let n=number(v) else{return nil};weight=n}else{weight=1}
                }else if let tuple=raw as? [Any],tuple.count>=2,let a=tuple[0] as? String,let b=tuple[1] as? String{
                    from=a;to=b
                    if tuple.count>2{guard let n=number(tuple[2]) else{return nil};weight=n}else{weight=1}
                }else{return nil}
                guard let a=lookup[from],let b=lookup[to],weight>=0 else{return nil}
                if weight>0{edges.append(Edge(from:a,to:b,weight:weight))}
            }
        }
        guard !edges.isEmpty else{return nil}
        var plot=AdvancedPlotIOS();let count=names.count
        if type=="sankey"{
            let sources=Array(Set(edges.map(\.from))).sorted(),targets=Array(Set(edges.map(\.to))).sorted()
            let outgoing=Dictionary(grouping:edges,by:\.from).mapValues{$0.reduce(0){$0+$1.weight}}
            let incoming=Dictionary(grouping:edges,by:\.to).mapValues{$0.reduce(0){$0+$1.weight}}
            let total=edges.reduce(0){$0+$1.weight}
            let sourceGap=min(0.012,0.20/Double(sources.count)),targetGap=min(0.012,0.20/Double(targets.count))
            var sh:[Int:Double]=[:],th:[Int:Double]=[:],sc:[Int:Double]=[:],tc:[Int:Double]=[:]
            var sy=0.05,ty=0.05
            for id in sources{
                let h=(0.90-sourceGap*Double(sources.count-1))*(outgoing[id] ?? 0)/total
                sh[id]=h;sc[id]=sy;plot.marks.append(.rectangle(CGRect(x:0.03,y:sy,width:0.06,height:h),id,0.9))
                plot.row("Source · \(names[id])",format(outgoing[id] ?? 0),point(0.06,sy+h/2),id);sy+=h+sourceGap
            }
            for id in targets{
                let h=(0.90-targetGap*Double(targets.count-1))*(incoming[id] ?? 0)/total
                th[id]=h;tc[id]=ty;plot.marks.append(.rectangle(CGRect(x:0.91,y:ty,width:0.06,height:h),id,0.9))
                plot.row("Target · \(names[id])",format(incoming[id] ?? 0),point(0.94,ty+h/2),id);ty+=h+targetGap
            }
            for e in edges{
                let a=sc[e.from] ?? 0,b=tc[e.to] ?? 0
                let h1=(sh[e.from] ?? 0)*e.weight/(outgoing[e.from] ?? e.weight),h2=(th[e.to] ?? 0)*e.weight/(incoming[e.to] ?? e.weight)
                let upper=(0...20).map{i->CGPoint in let t=Double(i)/20,s=t*t*(3-2*t);return point(0.09+0.82*t,a+(b-a)*s)}
                let lower=(0...20).reversed().map{i->CGPoint in let t=Double(i)/20,s=t*t*(3-2*t);return point(0.09+0.82*t,a+h1+(b+h2-a-h1)*s)}
                plot.marks.append(.polygon(upper+lower,e.from,0.30));sc[e.from]=a+h1;tc[e.to]=b+h2
                plot.row("\(names[e.from]) → \(names[e.to])",format(e.weight),point(0.5,(a+b+h1/2+h2/2)/2),e.from)
            }
            plot.height=min(1000,max(240,CGFloat(max(sources.count,targets.count))*30))
            return plot
        }
        plot.radial=true;plot.height=300
        if type=="chord"{
            var totals=Array(repeating:0.0,count:count)
            for e in edges{totals[e.from]+=e.weight;totals[e.to]+=e.weight}
            let sum=totals.reduce(0,+),gap=min(0.045,Double.pi/Double(count)),free=2*Double.pi-gap*Double(count)
            var cursor = -Double.pi/2,starts:[Double]=[],spans:[Double]=[]
            for i in names.indices{
                let width=free*totals[i]/sum;starts.append(cursor);spans.append(width)
                let arc=(0...32).map{polar(cursor+width*Double($0)/32,0.43)}
                plot.marks.append(.line(arc,i,7))
                plot.row(names[i],"Total connected flow \(format(totals[i]))",polar(cursor+width/2,0.43),i);cursor+=width+gap
            }
            var used=starts
            for e in edges{
                let a=used[e.from],da=spans[e.from]*e.weight/totals[e.from]
                used[e.from]+=da
                let b=used[e.to],db=spans[e.to]*e.weight/totals[e.to]
                used[e.to]+=db
                let p0=polar(a,0.41),p1=polar(a+da,0.41),p2=polar(b,0.41),p3=polar(b+db,0.41)
                func curve(_ from:CGPoint,_ to:CGPoint)->[CGPoint]{
                    (0...20).map{i in let t=CGFloat(i)/20,u=1-t;return CGPoint(x:u*u*from.x+2*u*t*0.5+t*t*to.x,y:u*u*from.y+2*u*t*0.5+t*t*to.y)}
                }
                plot.marks.append(.polygon(curve(p0,p3)+curve(p2,p1),e.from,0.30))
                plot.row("\(names[e.from]) → \(names[e.to])",format(e.weight),point(0.5,0.5),e.from)
            }
            return plot
        }
        var positions=names.indices.map{polar(-Double.pi/2+2*Double.pi*Double($0)/Double(count),0.40)}
        if type=="force" && count>1{
            for iteration in 0..<90{
                if Task.isCancelled{return nil}
                var forces=Array(repeating:CGPoint.zero,count:count)
                for i in 0..<count{for j in (i+1)..<count{
                    let dx=positions[i].x-positions[j].x,dy=positions[i].y-positions[j].y
                    let d=max(0.025,hypot(dx,dy)),m=0.0008/(d*d)
                    forces[i].x+=dx/d*m;forces[i].y+=dy/d*m;forces[j].x-=dx/d*m;forces[j].y-=dy/d*m
                }}
                for e in edges{
                    let dx=positions[e.to].x-positions[e.from].x,dy=positions[e.to].y-positions[e.from].y
                    let d=max(0.001,hypot(dx,dy)),m=(d-0.20)*0.13
                    forces[e.from].x+=dx/d*m;forces[e.from].y+=dy/d*m
                    forces[e.to].x-=dx/d*m;forces[e.to].y-=dy/d*m
                }
                let cooling=CGFloat(1-Double(iteration)/100)
                for i in positions.indices{
                    let dx=max(-0.035,min(0.035,forces[i].x))*cooling,dy=max(-0.035,min(0.035,forces[i].y))*cooling
                    positions[i].x=min(0.92,max(0.08,positions[i].x+dx))
                    positions[i].y=min(0.92,max(0.08,positions[i].y+dy))
                }
            }
        }
        for e in edges{
            plot.marks.append(.line([positions[e.from],positions[e.to]],-1,1))
            plot.row("\(names[e.from]) → \(names[e.to])",format(e.weight),CGPoint(x:(positions[e.from].x+positions[e.to].x)/2,y:(positions[e.from].y+positions[e.to].y)/2),e.from)
        }
        for i in names.indices {
            plot.marks.append(.dot(positions[i],i,6))
            plot.row(names[i],"Connections: \(edges.filter{$0.from==i || $0.to==i}.count)",positions[i],i)
        }
        return plot
    }

    private struct Tree {
        let title:String
        let weight:Double?
        let distance:Double?
        let children:[Tree]
        var leaves:Int{children.isEmpty ? 1:children.reduce(0){$0+$1.leaves}}
        var depth:Int{1+(children.map(\.depth).max() ?? 0)}
        var maxDistance:Double{max(distance ?? 0,children.map(\.maxDistance).max() ?? 0)}
        var mass:Double? {
            if children.isEmpty{return weight}
            let values=children.compactMap(\.mass)
            guard values.count==children.count else{return nil}
            return values.reduce(0,+)
        }
    }
    static func tree(_ obj:[String:Any],type:String)->AdvancedPlotIOS?{
        guard let root=obj["root"] as? [String:Any] else{return nil}
        var budget=300
        func read(_ raw:[String:Any],depth:Int)->Tree?{
            guard budget>0,depth<=12 else{return nil};budget-=1
            let rawChildren=raw["children"] as? [[String:Any]] ?? []
            let children=rawChildren.compactMap{read($0,depth:depth+1)}
            guard children.count==rawChildren.count else{return nil}
            let w=number(raw["value"]),d=number(raw["distance"])
            if let w,w<0{return nil};if let d,d<0{return nil}
            return Tree(title:name(raw,["label","name"],fallback:"Node"),weight:w,distance:d,children:children)
        }
        guard let tree=read(root,depth:0) else{return nil}
        var plot=AdvancedPlotIOS()
        if type=="sunburst"{
            guard let total=tree.mass,total>0 else{return nil}
            plot.radial=true;plot.height=300
            let ring=0.44/Double(max(1,tree.depth-1))
            func visit(_ node:Tree,_ depth:Int,_ start:Double,_ sweep:Double,_ hue:Int){
                guard let mass=node.mass,mass>0 else{return}
                let inner=Double(depth)*ring,outer=inner+ring-0.003
                let outerPoints=(0...40).map{polar(start+sweep*Double($0)/40,outer)}
                let innerPoints=(0...40).reversed().map{polar(start+sweep*Double($0)/40,inner)}
                plot.marks.append(.polygon(outerPoints+innerPoints,hue,0.88-0.035*Double(min(depth,8))))
                plot.row(node.title,format(mass),polar(start+sweep/2,(inner+outer)/2),hue)
                var at=start
                for (i,child) in node.children.enumerated(){let angle=sweep*(child.mass ?? 0)/mass;visit(child,depth+1,at,angle,hue+i+1);at+=angle}
            }
            if tree.children.isEmpty{visit(tree,0,-Double.pi/2,2*Double.pi,0)}
            else{var at = -Double.pi/2;for(i,child) in tree.children.enumerated(){let sweep=2*Double.pi*(child.mass ?? 0)/total;visit(child,0,at,sweep,i);at+=sweep}}
            plot.note="Ring sectors proportional to descendant leaf values."
        }else{
            let leaves=max(1,tree.leaves),maxD=tree.maxDistance,depth=max(1,tree.depth-1)
            plot.minimumWidth=min(1400,max(280,CGFloat(leaves)*48))
            var slot=0
            func visit(_ node:Tree,_ level:Int)->CGPoint{
                if node.children.isEmpty{
                    let p=point(0.04+0.92*(Double(slot)+0.5)/Double(leaves),0.92);slot+=1
                    plot.marks.append(.dot(p,0,3));plot.row(node.title,node.weight.map{format($0)} ?? "Leaf",p,0);return p
                }
                let kids=node.children.map{visit($0,level+1)}
                let x=kids.reduce(CGFloat.zero){$0+$1.x}/CGFloat(kids.count)
                let y:CGFloat=maxD>0 ? CGFloat(0.92-0.84*(node.distance ?? 0)/maxD):CGFloat(0.08+0.84*Double(level)/Double(depth))
                let p=CGPoint(x:x,y:y)
                for kid in kids{plot.marks.append(.line([kid,CGPoint(x:kid.x,y:y),p],0,1.5))}
                plot.row(node.title,node.distance.map{"Merge distance \(format($0))"} ?? "Hierarchy level \(level)",p,0)
                return p
            }
            _=visit(tree,0)
            plot.note=maxD>0 ? "Vertical scale: supplied merge distances.":"Vertical scale: hierarchy depth (no merge distances supplied)."
        }
        return plot
    }
}

private extension Double {
    func clamped(to range:ClosedRange<Double>)->Double{min(range.upperBound,max(range.lowerBound,self))}
}

struct AdvancedChartViewIOS: View {
    let type:String
    let obj:[String:Any]
    let accent:Color
    @State private var model:AdvancedPlotIOS?
    @State private var ready=false
    @State private var selected:Int?
    @State private var dataExpanded=false
    @State private var observationPage=0
    private let observationsPerPage=40
    @ScaledMetric(relativeTo:.caption) private var labelWidth:CGFloat=140
    @ScaledMetric(relativeTo:.body) private var baseFont:CGFloat=15

    private func color(_ index:Int)->Color{
        if index == -1{return Aero.textSecondary.opacity(0.35)}
        if index == -2{return Aero.text}
        let colors:[Color]=[accent,.teal,.orange,.purple,.blue,.pink,.green,.indigo,.cyan,.brown]
        return colors[max(0,index)%colors.count]
    }
    var body:some View{
        VStack(alignment:.leading,spacing:10){
            if let model{
                if model.wordCloud{
                    let maximum=max(1e-12,model.rows.map(\.weight).max() ?? 1)
                    LazyVGrid(columns:[GridItem(.adaptive(minimum:labelWidth),spacing:8)],spacing:8){
                        ForEach(model.rows){row in
                            Button{selected=row.id}label:{
                                Text(row.title).font(.system(size:baseFont*(1+sqrt(row.weight/maximum)),weight:.semibold))
                                    .foregroundStyle(color(row.hue))
                                    .frame(maxWidth:.infinity,minHeight:44)
                                    .multilineTextAlignment(.center)
                            }.buttonStyle(.plain).accessibilityLabel("\(row.title), \(row.detail)")
                        }
                    }
                }else{
                    ResponsivePlotViewportIOS(minimumWidth:model.minimumWidth){
                        Canvas{context,size in
                            let w=model.radial ? min(size.width,size.height):size.width
                            let h=model.radial ? w:size.height
                            let ox=(size.width-w)/2,oy=(size.height-h)/2
                            func at(_ p:CGPoint)->CGPoint{CGPoint(x:ox+p.x*w,y:oy+p.y*h)}
                            for mark in model.marks{
                                switch mark{
                                case .line(let vertices,let hue,let width):
                                    guard let first=vertices.first else{continue}
                                    var path=Path();path.move(to:at(first));for p in vertices.dropFirst(){path.addLine(to:at(p))}
                                    context.stroke(path,with:.color(color(hue)),style:StrokeStyle(lineWidth:width,lineCap:.round,lineJoin:.round))
                                case .polygon(let vertices,let hue,let alpha):
                                    guard let first=vertices.first else{continue}
                                    var path=Path();path.move(to:at(first));for p in vertices.dropFirst(){path.addLine(to:at(p))};path.closeSubpath()
                                    context.fill(path,with:.color(color(hue).opacity(alpha)))
                                case .rectangle(let rect,let hue,let alpha):
                                    guard rect.width>0,rect.height>0 else{continue}
                                    let p=at(rect.origin)
                                    context.fill(Path(CGRect(x:p.x,y:p.y,width:rect.width*w,height:rect.height*h)),with:.color(color(hue).opacity(alpha)))
                                case .dot(let p,let hue,let radius):
                                    let c=at(p);context.fill(Path(ellipseIn:CGRect(x:c.x-radius,y:c.y-radius,width:radius*2,height:radius*2)),with:.color(color(hue)))
                                }
                            }
                            if let row=model.rows.first(where:{$0.id==selected}){
                                let p=at(row.anchor);context.stroke(Path(ellipseIn:CGRect(x:p.x-9,y:p.y-9,width:18,height:18)),with:.color(Aero.text),lineWidth:2)
                            }
                        }
                        .frame(height:model.height)
                        .overlay{
                            GeometryReader{geometry in
                                Rectangle().fill(.clear).contentShape(Rectangle())
                                    .gesture(SpatialTapGesture().onEnded{event in
                                        let size=geometry.size,w=model.radial ? min(size.width,size.height):size.width
                                        let h=model.radial ? w:size.height
                                        let x=(event.location.x-(size.width-w)/2)/max(1,w)
                                        let y=(event.location.y-(size.height-h)/2)/max(1,h)
                                        guard (0...1).contains(x),(0...1).contains(y) else{return}
                                        selected=model.rows.min{a,b in
                                            hypot((a.anchor.x-x)*w,(a.anchor.y-y)*h)<hypot((b.anchor.x-x)*w,(b.anchor.y-y)*h)
                                        }?.id
                                    })
                            }
                        }
                        .accessibilityLabel("\(type) chart with \(model.rows.count) observations")
                        .clipped()
                    }
                }
                if !model.note.isEmpty{Text(model.note).font(.caption).foregroundStyle(Aero.textSecondary)}
                let pageCount=max(1,(model.rows.count+observationsPerPage-1)/observationsPerPage)
                let page=min(max(0,observationPage),pageCount-1)
                let visibleRows=Array(model.rows.dropFirst(page*observationsPerPage).prefix(observationsPerPage))
                if pageCount>1{
                    HStack(spacing:8){
                        Button("Previous"){observationPage=max(0,page-1)}.disabled(page==0).frame(minHeight:44)
                        Spacer(minLength:0)
                        Text("\(page+1) / \(pageCount)").font(.caption.monospacedDigit())
                        Spacer(minLength:0)
                        Button("Next"){observationPage=min(pageCount-1,page+1)}.disabled(page+1==pageCount).frame(minHeight:44)
                    }.font(.subheadline)
                }
                Picker("Inspect observation",selection:$selected){
                    Text("Choose an observation").tag(Optional<Int>.none)
                    if let current=model.rows.first(where:{$0.id==selected}),!visibleRows.contains(where:{$0.id==current.id}){
                        Text(current.title).tag(Optional(current.id))
                    }
                    ForEach(visibleRows){row in Text(row.title).tag(Optional(row.id))}
                }.pickerStyle(.menu).frame(minHeight:44).accessibilityIdentifier("chart.observation.picker")
                if let row=model.rows.first(where:{$0.id==selected}){
                    VStack(alignment:.leading,spacing:3){
                        Text(row.title).font(.subheadline.weight(.semibold))
                        Text(row.detail).font(.caption.monospacedDigit()).foregroundStyle(Aero.textSecondary)
                    }.frame(maxWidth:.infinity,alignment:.leading).textSelection(.enabled)
                }
                DisclosureGroup("Observation data (\(model.rows.count) total)",isExpanded:$dataExpanded){
                    if dataExpanded{
                        ForEach(visibleRows){row in
                            VStack(alignment:.leading,spacing:3){
                                HStack(alignment:.firstTextBaseline,spacing:6){
                                    Circle().fill(color(row.hue)).frame(width:8,height:8)
                                    Text(row.title).font(.subheadline)
                                }
                                Text(row.detail).font(.caption).foregroundStyle(Aero.textSecondary)
                            }.frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,4)
                        }
                    }
                }.font(.subheadline)
            }else if ready{
                unsupportedChartSourceIOS(obj,message:"The supplied data is incomplete or exceeds this chart's supported dimensions. Original data is preserved.")
            }else{
                HStack(spacing:8){ProgressView();Text("Preparing visualization…").font(.caption)}
                    .frame(maxWidth:.infinity,minHeight:76)
            }
        }
        .task{
            let input=AdvancedChartInputIOS(type:type,object:obj)
            let worker=Task.detached(priority:.userInitiated){AdvancedChartBuilderIOS.build(input)}
            let result=await withTaskCancellationHandler(operation:{await worker.value},onCancel:{worker.cancel()})
            guard !Task.isCancelled else{return}
            model=result;ready=true
        }
    }
}
